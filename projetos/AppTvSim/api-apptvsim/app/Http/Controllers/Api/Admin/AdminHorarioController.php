<?php

namespace App\Http\Controllers\Api\Admin;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreHorarioRequest;
use App\Http\Requests\Admin\UpdateHorarioRequest;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Horario;
use App\Models\Scopes\PublishedScope;
use App\Services\PlayerTvSim\PlayerTvSimException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminHorarioController extends Controller
{
    use AuthorizesCanalWrites;

    private const SECONDS_PER_DAY = 86_400;

    public function __construct(
        private readonly VideoPlaybackProvider $videoProvider,
    ) {}

    public function index(Request $request): JsonResponse
    {
        $request->validate(['canal' => ['required', 'string']]);

        $canalId = Canal::query()->where('uuid', $request->input('canal'))->value('id');

        if ($canalId === null) {
            return response()->json([
                'error' => ['code' => 'CANAL_NOT_FOUND', 'message' => 'Canal não encontrado ou inativo.', 'details' => null],
            ], 404);
        }

        if ($response = $this->assertCanReadCanal($canalId, $request->user())) {
            return $response;
        }

        // Grade de uma semana é pequena (poucas dezenas de linhas) — sem
        // paginação, o admin renderiza a grade inteira de uma vez.
        $horarios = Horario::query()
            ->where('canal_id', $canalId)
            ->with(['content', 'episode.season.content'])
            ->orderBy('day_of_week')
            ->orderBy('start_time')
            ->get();

        return response()->json(['data' => $horarios->map(fn (Horario $h) => $this->formatItem($h))->values()]);
    }

    public function store(StoreHorarioRequest $request): JsonResponse
    {
        $payload = $request->validated();
        $canalUuid = $payload['canal'];
        unset($payload['canal']);

        $canal = $this->resolveCanalForWrite($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $resolved = $this->resolveContentReference($payload, $canal->id);
        if ($resolved instanceof JsonResponse) {
            return $resolved;
        }
        unset($payload['content'], $payload['episode']);
        [$payload['content_id'], $payload['episode_id']] = $resolved;

        if ($businessError = $this->prepareAndValidateBusinessRules(
            $payload,
            $canal->id,
            excludeId: null,
            calculateContentEnd: true,
        )) {
            return $businessError;
        }

        $horario = new Horario($payload);
        $horario->canal_id = $canal->id;
        $horario->save();

        return response()->json(['data' => $this->formatItem($this->freshHorario($horario))], 201);
    }

    public function update(UpdateHorarioRequest $request, string $uuid): JsonResponse
    {
        $horario = $this->resolveHorario($uuid);

        if ($response = $this->assertCanWriteToCanal($horario->canal_id, $request->user())) {
            return $response;
        }

        $validated = $request->validated();

        if (array_key_exists('content', $validated) || array_key_exists('episode', $validated)) {
            $resolved = $this->resolveContentReference($validated, $horario->canal_id);
            if ($resolved instanceof JsonResponse) {
                return $resolved;
            }
            unset($validated['content'], $validated['episode']);
            [$validated['content_id'], $validated['episode_id']] = $resolved;
        }

        $finalType = $validated['type'] ?? $horario->type;

        // Mesmo quando `type` é omitido numa atualização parcial, o fim
        // de um bloco de conteúdo continua sendo propriedade do servidor.
        if ($finalType === 'conteudo' && array_key_exists('end_time', $validated)) {
            return $this->horarioValidationError(
                'end_time',
                'O fim de um bloco de conteúdo é calculado automaticamente pela duração do vídeo.',
            );
        }

        // Ao trocar conteúdo por comercial não reutiliza silenciosamente o
        // fim antes derivado do vídeo: o novo intervalo precisa de fim próprio.
        if (
            $finalType === 'comercial'
            && $horario->type !== 'comercial'
            && ! array_key_exists('end_time', $validated)
        ) {
            return $this->horarioValidationError(
                'end_time',
                'Informe o horário de término do bloco comercial.',
            );
        }

        $merged = array_merge(
            $horario->only(['type', 'day_of_week', 'start_time', 'end_time', 'content_id', 'episode_id']),
            $validated
        );

        // Consultar o provider só quando algo que determina o fim mudou.
        // Alterar is_active ou o dia preserva o fim já derivado e não fica
        // dependente da disponibilidade externa.
        $calculateContentEnd = $finalType === 'conteudo' && (
            $horario->type !== 'conteudo'
            || array_key_exists('start_time', $validated)
            || array_key_exists('content_id', $validated)
            || array_key_exists('episode_id', $validated)
        );

        if ($businessError = $this->prepareAndValidateBusinessRules(
            $merged,
            $horario->canal_id,
            excludeId: $horario->id,
            calculateContentEnd: $calculateContentEnd,
        )) {
            return $businessError;
        }

        if ($calculateContentEnd) {
            $validated['end_time'] = $merged['end_time'];
        }

        $horario->fill($validated)->save();

        return response()->json(['data' => $this->formatItem($this->freshHorario($horario))]);
    }

    public function destroy(Request $request, string $uuid): JsonResponse
    {
        $horario = $this->resolveHorario($uuid);

        if ($response = $this->assertCanWriteToCanal($horario->canal_id, $request->user())) {
            return $response;
        }

        $horario->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function resolveHorario(string $uuid): Horario
    {
        return Horario::query()->where('uuid', $uuid)->firstOrFail();
    }

    private function freshHorario(Horario $horario): Horario
    {
        return $horario->fresh(['content', 'episode.season.content']);
    }

    /**
     * Resolve os uuids de content/episode do payload pros ids internos,
     * validando que existem e pertencem ao mesmo canal do horario (evita um
     * canal "emprestar" conteúdo de outro tenant — mesmo princípio de
     * resolveRelatedContent em AdminShortsController). Série/minissérie não
     * tem vídeo próprio (só episódio tem), então content não aceita esses
     * tipos.
     *
     * @return array{0: ?int, 1: ?int}|JsonResponse [content_id, episode_id]
     */
    private function resolveContentReference(array $payload, int $canalId): array|JsonResponse
    {
        $contentUuid = $payload['content'] ?? null;
        $episodeUuid = $payload['episode'] ?? null;

        $contentId = null;
        if ($contentUuid !== null) {
            $content = Content::withoutGlobalScope(PublishedScope::class)->where('uuid', $contentUuid)->first();

            if ($content === null || $content->canal_id !== $canalId) {
                return $this->horarioValidationError('content', 'Conteúdo não encontrado neste canal.');
            }

            if (in_array($content->type, ['series', 'miniseries'], true)) {
                return $this->horarioValidationError('content', 'Série/minissérie não pode ser agendada direto — escolha um episódio específico.');
            }

            $contentId = $content->id;
        }

        $episodeId = null;
        if ($episodeUuid !== null) {
            $episode = Episode::query()->where('uuid', $episodeUuid)->first();

            if ($episode === null || $episode->canal_id !== $canalId) {
                return $this->horarioValidationError('episode', 'Episódio não encontrado neste canal.');
            }

            $episodeId = $episode->id;
        }

        return [$contentId, $episodeId];
    }

    private function prepareAndValidateBusinessRules(
        array &$merged,
        int $canalId,
        ?int $excludeId,
        bool $calculateContentEnd,
    ): ?JsonResponse {
        $hasContent = ! empty($merged['content_id']);
        $hasEpisode = ! empty($merged['episode_id']);

        if ($merged['type'] === 'conteudo' && $hasContent === $hasEpisode) {
            return $this->horarioValidationError('content', 'Bloco do tipo conteudo precisa referenciar exatamente um conteúdo ou episódio.');
        }

        if ($merged['type'] === 'comercial' && ($hasContent || $hasEpisode)) {
            return $this->horarioValidationError('content', 'Bloco do tipo comercial não pode referenciar conteúdo.');
        }

        if ($merged['type'] === 'conteudo' && $calculateContentEnd) {
            $calculated = $this->calculateContentEndTime($merged);
            if ($calculated instanceof JsonResponse) {
                return $calculated;
            }

            $merged['end_time'] = $calculated;
        }

        if (empty($merged['end_time'])) {
            return $this->horarioValidationError('end_time', 'Informe o horário de término do bloco comercial.');
        }

        if ($merged['end_time'] <= $merged['start_time']) {
            return $this->horarioValidationError('end_time', 'O horário de término precisa ser depois do horário de início.');
        }

        $overlaps = Horario::query()
            ->where('canal_id', $canalId)
            ->where('day_of_week', $merged['day_of_week'])
            ->when($excludeId !== null, fn ($q) => $q->where('id', '!=', $excludeId))
            ->where('start_time', '<', $merged['end_time'])
            ->where('end_time', '>', $merged['start_time'])
            ->exists();

        if ($overlaps) {
            return $this->horarioValidationError('start_time', 'Já existe um bloco nesse horário para esse dia da semana.');
        }

        return null;
    }

    /**
     * Calcula o fim a partir da duração real do arquivo no provider. O
     * provider pode devolver fração de segundo, enquanto TIME armazena
     * segundos inteiros; arredondar pra cima impede cortar o fim do vídeo e
     * limita a eventual folga a menos de um segundo.
     *
     * @param  array<string, mixed>  $merged
     */
    private function calculateContentEndTime(array $merged): string|JsonResponse
    {
        $field = ! empty($merged['content_id']) ? 'content' : 'episode';
        $videoRef = null;

        if ($field === 'content') {
            $videoRef = Content::withoutGlobalScope(PublishedScope::class)
                ->whereKey($merged['content_id'])
                ->value('video_ref');
        } else {
            $videoRef = Episode::query()
                ->whereKey($merged['episode_id'])
                ->value('video_ref');
        }

        if (! is_string($videoRef) || trim($videoRef) === '') {
            return $this->horarioValidationError(
                $field,
                'O conteúdo selecionado precisa ter um vídeo vinculado antes de entrar na grade.',
            );
        }

        try {
            $videoInfo = $this->videoProvider->getVideoInfo($videoRef);
        } catch (PlayerTvSimException) {
            return $this->videoMetadataUnavailable();
        }

        $duration = $videoInfo?->durationSeconds;
        if ($duration === null || ! is_finite($duration) || $duration <= 0) {
            return $this->horarioValidationError(
                $field,
                'A duração total do vídeo ainda não está disponível. Aguarde o processamento e tente novamente.',
            );
        }

        $startSeconds = $this->timeToSeconds($merged['start_time']);
        if ($duration > self::SECONDS_PER_DAY - $startSeconds) {
            return $this->horarioValidationError(
                'start_time',
                'A duração do vídeo ultrapassa o fim do dia. Escolha um horário inicial anterior.',
            );
        }

        $endSeconds = $startSeconds + (int) ceil($duration);

        return $this->secondsToTime($endSeconds);
    }

    private function timeToSeconds(string $time): int
    {
        [$hour, $minute, $second] = array_pad(array_map('intval', explode(':', $time)), 3, 0);

        return ($hour * 3600) + ($minute * 60) + $second;
    }

    private function secondsToTime(int $seconds): string
    {
        $hour = intdiv($seconds, 3600);
        $minute = intdiv($seconds % 3600, 60);
        $second = $seconds % 60;

        return sprintf('%02d:%02d:%02d', $hour, $minute, $second);
    }

    private function horarioValidationError(string $field, string $message): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'VALIDATION_ERROR', 'message' => $message, 'details' => [$field => [$message]]],
        ], 422);
    }

    private function videoMetadataUnavailable(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'VIDEO_METADATA_UNAVAILABLE',
                'message' => 'Não foi possível consultar a duração do vídeo agora. Tente novamente em instantes.',
                'details' => null,
            ],
        ], 503);
    }

    private function formatItem(Horario $horario): array
    {
        return [
            'id' => $horario->uuid,
            'type' => $horario->type,
            'day_of_week' => $horario->day_of_week,
            'start_time' => $this->formatTime($horario->start_time),
            'end_time' => $this->formatTime($horario->end_time),
            'is_active' => $horario->is_active,
            'content' => $horario->content ? [
                'id' => $horario->content->uuid,
                'title' => $horario->content->title,
                'type' => $horario->content->type,
                'thumbnail_url' => $horario->content->thumbnail_url,
            ] : null,
            'episode' => $horario->episode ? [
                'id' => $horario->episode->uuid,
                'content_id' => $horario->episode->season?->content?->uuid,
                'title' => $horario->episode->title,
                'number' => $horario->episode->number,
                'thumbnail_url' => $horario->episode->thumbnail_url,
                'series_title' => $horario->episode->season?->content?->title,
                'season_number' => $horario->episode->season?->number,
            ] : null,
            'updated_at' => $horario->updated_at?->toIso8601String(),
        ];
    }

    private function formatTime(string $time): string
    {
        $withSeconds = substr($time, 0, 8);

        return str_ends_with($withSeconds, ':00') ? substr($withSeconds, 0, 5) : $withSeconds;
    }
}
