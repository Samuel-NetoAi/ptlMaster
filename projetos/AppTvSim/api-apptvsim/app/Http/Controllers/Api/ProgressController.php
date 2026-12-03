<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\Episode;
use App\Models\WatchProgress;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class ProgressController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);

        $entries = WatchProgress::query()
            ->with(['content', 'episode.season'])
            ->where('user_id', $request->user()->id)
            ->when(! $request->boolean('include_completed'), fn ($query) => $query->where('completed', false))
            ->where('position_seconds', '>', 0)
            ->whereNull('cleared_at')
            ->whereHas('content', fn ($query) => $query->where('type', '!=', 'short'))
            ->orderByDesc('last_watched_at')
            ->limit($perPage)
            ->get()
            // Conteúdo despublicado/removido some do eager load (PublishedScope
            // + SoftDeletes) mas o registro de progresso continua existindo —
            // sem filtrar, formatEntry() quebra a listagem inteira. Short também
            // é excluído aqui: tem feed próprio (ShortsController), nunca deveria
            // aparecer em "Continuar assistindo".
            ->filter(fn (WatchProgress $progress) => $progress->content !== null && $progress->content->type !== 'short')
            ->values()
            ->map(fn (WatchProgress $progress) => $this->formatEntry($progress));

        return response()->json([
            'data' => $entries,
            'meta' => [
                'next_cursor' => null,
                'has_more' => false,
                'total' => $entries->count(),
            ],
        ]);
    }

    public function show(Request $request, string $contentId): JsonResponse
    {
        $content = Content::query()->where('uuid', $contentId)->firstOrFail();
        $progress = WatchProgress::query()
            ->with(['content', 'episode.season'])
            ->firstWhere([
                'user_id' => $request->user()->id,
                'content_id' => $content->id,
            ]);

        return response()->json([
            'data' => $this->formatEntry($progress ?? $this->emptyProgress($content)),
        ]);
    }

    public function update(Request $request, string $contentId): JsonResponse
    {
        $payload = $request->validate([
            'episode_id' => ['nullable', 'string', 'uuid'],
            'position_seconds' => ['required', 'integer', 'min:0'],
            'completed' => ['required', 'boolean'],
            'duration_seconds' => ['nullable', 'integer', 'min:1'],
            ...$this->revisionRules(),
        ]);
        $content = Content::query()->where('uuid', $contentId)->firstOrFail();
        $episode = $this->resolveEpisode($content, $payload['episode_id'] ?? null);

        return $this->writeProgress($request, $content, $payload, $episode, false);
    }

    public function destroy(Request $request, string $contentId): JsonResponse
    {
        $payload = $request->validate($this->revisionRules());
        $content = Content::query()->where('uuid', $contentId)->firstOrFail();

        return $this->writeProgress($request, $content, $payload, null, true);
    }

    private function revisionRules(): array
    {
        return [
            'base_revision' => ['required_with:operation_id', 'integer', 'min:0', 'max:9007199254740990'],
            'operation_id' => ['required_with:base_revision', 'uuid'],
        ];
    }

    private function writeProgress(Request $request, Content $content, array $payload, ?Episode $episode, bool $clear): JsonResponse
    {
        $versioned = array_key_exists('base_revision', $payload);
        if (! $versioned && config('progress.require_revision')) {
            return response()->json(['error' => [
                'code' => 'PROGRESS_UPDATE_REQUIRED',
                'message' => 'Atualize o aplicativo para sincronizar seu progresso.',
            ]], 428);
        }
        $operation = $payload['operation_id'] ?? null;
        // Campos semânticos normalizados: retries preservam a operação e a base.
        $hash = hash('sha256', json_encode([
            'clear' => $clear, 'base_revision' => $versioned ? (int) $payload['base_revision'] : null,
            'episode_id' => $episode?->uuid,
            'position_seconds' => $clear ? 0 : (int) $payload['position_seconds'],
            'duration_seconds' => ! $clear && isset($payload['duration_seconds']) ? (int) $payload['duration_seconds'] : null,
            'completed' => $clear ? false : (bool) $payload['completed'],
        ], JSON_THROW_ON_ERROR));

        return DB::transaction(function () use ($request, $content, $payload, $episode, $clear, $versioned, $operation, $hash) {
            $attributes = ['user_id' => $request->user()->id, 'content_id' => $content->id];
            $progress = WatchProgress::query()->where($attributes)->first();
            if ($progress === null && $versioned && (int) $payload['base_revision'] !== 0) {
                return $this->conflict($this->emptyProgress($content));
            }
            try {
                $progress ??= WatchProgress::query()->createOrFirst($attributes);
            } catch (UniqueConstraintViolationException) {
                $progress = WatchProgress::query()->where($attributes)->firstOrFail();
            }
            // Serializa também clientes antigos, que não trazem revisão, e
            // mantém a resposta consistente com a escrita até o commit.
            $progress = WatchProgress::query()->whereKey($progress->id)->lockForUpdate()->firstOrFail();
            $progress->load(['content', 'episode.season']);
            if ($versioned && $progress->last_operation_id === $operation) {
                if (! hash_equals((string) $progress->last_operation_hash, $hash)) {
                    return response()->json(['error' => [
                        'code' => 'PROGRESS_OPERATION_MISMATCH',
                        'message' => 'Uma operação não pode ser reenviada com dados diferentes.',
                    ]], 422);
                }

                return $this->written($progress, $clear);
            }
            if ($versioned && $progress->revision !== (int) $payload['base_revision']) {
                return $this->conflict($progress);
            }
            $duration = $clear || $progress->episode_id !== $episode?->id ? null : $progress->duration_seconds;
            $values = [
                'episode_id' => $clear ? null : $episode?->id,
                'position_seconds' => $clear ? 0 : (int) $payload['position_seconds'],
                'duration_seconds' => $clear ? null : ($payload['duration_seconds'] ?? $duration),
                'completed' => $clear ? false : (bool) $payload['completed'],
                'last_watched_at' => $clear ? null : now(),
                'cleared_at' => $clear ? now() : null,
                'revision' => $progress->revision + 1,
                'last_operation_id' => $operation,
                'last_operation_hash' => $versioned ? $hash : null,
                'updated_at' => now(),
            ];
            $changed = WatchProgress::query()->whereKey($progress->id)
                ->where('revision', $progress->revision)->update($values);
            if ($changed !== 1) {
                return $this->conflict($progress->fresh(['content', 'episode.season']));
            }
            $progress->refresh()->load(['content', 'episode.season']);
            if (! $clear && $payload['position_seconds'] >= 30) {
                ContentView::record($content->id, $request->user()->id);
            }

            // DELETE mantém data=true para clientes antigos; metadata é aditiva.
            return $this->written($progress, $clear);
        }, 3);
    }

    private function written(WatchProgress $progress, bool $clear): JsonResponse
    {
        return response()->json($clear
            ? ['data' => true, 'meta' => ['progress' => $this->formatEntry($progress)['progress']]]
            : ['data' => $this->formatEntry($progress)]);
    }

    private function conflict(WatchProgress $progress): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'PROGRESS_CONFLICT', 'message' => 'O progresso foi atualizado em outro aparelho.'],
            'data' => $this->formatEntry($progress),
        ], 409);
    }

    private function resolveEpisode(Content $content, ?string $episodeUuid): ?Episode
    {
        if ($episodeUuid === null || $episodeUuid === '') {
            return null;
        }

        /** @var Episode|null $episode */
        $episode = Episode::query()
            ->where('uuid', $episodeUuid)
            ->whereHas('season', fn ($query) => $query->where('content_id', $content->id))
            ->first();

        if ($episode === null) {
            throw ValidationException::withMessages([
                'episode_id' => 'O episódio informado não pertence ao conteúdo selecionado.',
            ]);
        }

        return $episode;
    }

    private function emptyProgress(Content $content): WatchProgress
    {
        $progress = new WatchProgress([
            'position_seconds' => 0,
            'completed' => false,
            'last_watched_at' => null,
        ]);
        $progress->revision = 0;
        $progress->setRelation('content', $content);

        return $progress;
    }

    private function formatEntry(WatchProgress $progress): array
    {
        /** @var Content $content */
        $content = $progress->content;
        $episode = $progress->episode;
        $durationSeconds = ($episode?->duration_minutes ?? $content->duration_minutes);
        $durationSeconds = $progress->duration_seconds
            ?? ($durationSeconds === null ? null : $durationSeconds * 60);

        $percent = null;
        if ($durationSeconds !== null && $durationSeconds > 0) {
            $percent = (int) round(min(100, ($progress->position_seconds / $durationSeconds) * 100));
        }

        return [
            'content' => [
                'id' => $content->uuid,
                'title' => $content->title,
                'type' => $content->type,
                'thumbnail_url' => $content->thumbnail_url,
            ],
            'last_watched_at' => optional($progress->last_watched_at)?->toIso8601String(),
            'progress' => [
                'episode_id' => $episode?->uuid,
                'episode_number' => $episode?->number,
                'season_number' => $episode?->season?->number,
                'position_seconds' => $progress->position_seconds,
                'duration_seconds' => $durationSeconds,
                'percent_complete' => $percent,
                'completed' => $progress->completed,
                'revision' => $progress->revision,
                'cleared' => $progress->cleared_at !== null,
            ],
        ];
    }
}
