<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreSeasonRequest;
use App\Http\Requests\Admin\UpdateSeasonRequest;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class AdminSeasonController extends Controller
{
    use AuthorizesCanalWrites;

    public function index(Request $request, string $contentUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanReadCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $seasons = $content->seasons()
            ->withTrashed()
            ->with(['episodes' => fn ($query) => $query->withTrashed()])
            ->get()
            ->map(fn (Season $s) => $this->formatSeason($s));

        return response()->json(['data' => $seasons]);
    }

    public function show(Request $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanReadCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $season = $content->seasons()
            ->withTrashed()
            ->with(['episodes' => fn ($query) => $query->withTrashed()])
            ->where('uuid', $seasonUuid)
            ->firstOrFail();

        return response()->json(['data' => $this->formatSeason($season)]);
    }

    public function store(StoreSeasonRequest $request, string $contentUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        if (! \in_array($content->type, ['series', 'miniseries'], true)) {
            throw ValidationException::withMessages([
                'type' => 'Temporadas só podem ser adicionadas a séries ou minisséries.',
            ]);
        }

        $payload = $request->validated();
        $payload['display_order'] ??= ($content->seasons()->max('display_order') ?? 0) + 10;

        // make() (não create()) porque precisamos setar canal_id ANTES do
        // save() — se fosse depois, o creating() do BelongsToCanal já teria
        // rodado sem contexto (admin não tem CanalContext) e a coluna
        // NOT NULL rejeitaria o insert. content_id vem automático da relação
        // (nem season_id/content_id nem canal_id ficam em $fillable —
        // mass-assignment não deve poder definir nenhum dos dois, ver #2/#3
        // da auditoria de .specs/canais-multi-tenant-painel-inicial.md).
        $season = $content->seasons()->make($payload);
        $season->canal_id = $content->canal_id;
        $season->save();
        $season->load('episodes');

        return response()->json(['data' => $this->formatSeason($season)], 201);
    }

    public function update(UpdateSeasonRequest $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $season = $content->seasons()->where('uuid', $seasonUuid)->firstOrFail();

        $season->fill($request->validated())->save();
        $season->load('episodes');

        return response()->json(['data' => $this->formatSeason($season)]);
    }

    public function destroy(Request $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $season = $content->seasons()->where('uuid', $seasonUuid)->firstOrFail();

        $season->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    public function restore(Request $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $season = $content->seasons()->onlyTrashed()->where('uuid', $seasonUuid)->firstOrFail();

        $season->restore();
        $season->load('episodes');

        return response()->json(['data' => $this->formatSeason($season)]);
    }

    /**
     * Reordena temporadas de uma série pelo array de UUIDs recebido.
     * Posição no array determina display_order (índice * 10).
     */
    public function reorder(Request $request, string $contentUuid): JsonResponse
    {
        $request->validate([
            'ids' => ['required', 'array', 'min:1'],
            'ids.*' => ['required', 'string'],
        ]);

        $content = $this->resolveContent($contentUuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $ids = $request->input('ids');
        $seasons = $content->seasons()
            ->whereIn('uuid', $ids)
            ->get()
            ->keyBy('uuid');

        if ($seasons->count() !== \count($ids)) {
            return response()->json([
                'error' => [
                    'code' => 'VALIDATION_ERROR',
                    'message' => 'Um ou mais IDs de temporada não pertencem a esta série.',
                    'details' => null,
                ],
            ], 422);
        }

        DB::transaction(function () use ($ids, $seasons): void {
            foreach ($ids as $position => $uuid) {
                $seasons[$uuid]->update(['display_order' => ($position + 1) * 10]);
            }
        });

        $ordered = $content->seasons()->with('episodes')->get()
            ->map(fn (Season $s) => $this->formatSeason($s));

        return response()->json(['data' => $ordered]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function resolveContent(string $uuid): Content
    {
        return Content::withoutGlobalScope(PublishedScope::class)
            ->where('uuid', $uuid)
            ->firstOrFail();
    }

    private function formatSeason(Season $season): array
    {
        return [
            'id' => $season->uuid,
            'number' => $season->number,
            'title' => $season->title,
            'release_year' => $season->release_year,
            'display_order' => $season->display_order,
            'episode_count' => $season->episodes->count(),
            'deleted_at' => $season->deleted_at?->toIso8601String(),
            'episodes' => $season->episodes->map(fn ($e) => [
                'id' => $e->uuid,
                'number' => $e->number,
                'title' => $e->title,
                'synopsis' => $e->synopsis ?? '',
                'duration_minutes' => $e->duration_minutes,
                'thumbnail_url' => $e->thumbnail_url,
                'video_ref' => $e->video_ref,
                'display_order' => $e->display_order,
                'deleted_at' => $e->deleted_at?->toIso8601String(),
            ])->values(),
        ];
    }
}
