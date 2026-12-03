<?php

namespace App\Http\Controllers\Api\Admin;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Contracts\Video\VideoUploadProvider;
use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreShortRequest;
use App\Http\Requests\Admin\UpdateShortRequest;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use App\Support\PublicStorageUrl;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;

class AdminShortsController extends Controller
{
    use AuthorizesCanalWrites;

    public function __construct(
        private readonly VideoPlaybackProvider $playback,
    ) {}

    public function index(Request $request): JsonResponse
    {
        $query = Content::withoutGlobalScope(PublishedScope::class)
            ->withTrashed()
            ->with(['canal', 'relatedContent'])
            ->where('type', 'short');

        if (! $request->user()->isSuperAdmin()) {
            $query->whereIn('canal_id', $request->user()->canais()->pluck('canais.id'));
        }

        // Filtro de canal (achado de baixa severidade da auditoria de
        // multi-tenancy, 2026-08-06) — mesmo padrão de AdminContentController.
        if ($request->filled('canal')) {
            $canalId = Canal::query()->where('uuid', $request->input('canal'))->value('id');
            $query->where('canal_id', $canalId ?? -1);
        }

        if ($request->filled('search')) {
            $query->where('title', 'like', '%'.$request->input('search').'%');
        }

        $status = $request->input('status', 'all');
        if ($status === 'active') {
            $query->where('is_published', true)->whereNull('deleted_at');
        } elseif ($status === 'inactive') {
            $query->where('is_published', false)->whereNull('deleted_at');
        } elseif ($status === 'trashed') {
            $query->onlyTrashed();
        }

        $perPage = min(max((int) $request->input('per_page', 20), 1), 100);

        // Mesma ordem do feed do app (ShortsController::feed): mais recentes primeiro.
        $paginator = $query
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->paginate($perPage);

        return response()->json([
            'data' => collect($paginator->items())->map(fn (Content $c) => $this->formatShort($c)),
            'meta' => [
                'total' => $paginator->total(),
                'per_page' => $paginator->perPage(),
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
            ],
        ]);
    }

    public function store(StoreShortRequest $request): JsonResponse
    {
        $payload = $request->validated();
        $canalUuid = $payload['canal'];
        unset($payload['canal']);
        $relatedUuid = $payload['related_content'] ?? null;
        unset($payload['related_content']);
        $payload['type'] = 'short';
        $payload['release_year'] = now()->year;
        $payload['feed_order'] ??= Content::nextShortFeedOrder();

        if (! empty($payload['video_ref'])) {
            $this->assertVideoRefDoesNotExceed1080p($payload['video_ref']);
        }

        $canal = $this->resolveCanalForWrite($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $related = $this->resolveRelatedContent($relatedUuid, $canal->id);
        if ($related instanceof JsonResponse) {
            return $related;
        }
        $payload['related_content_id'] = $related?->id;
        $creatorUuid = $payload['creator_user'] ?? null;
        unset($payload['creator_user']);

        $short = new Content($payload);
        $short->canal_id = $canal->id;
        $short->creator_user_id = $this->creatorId($creatorUuid);
        $short->save();

        return response()->json(['data' => $this->formatShort($short)], 201);
    }

    public function show(Request $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanReadCanal($short->canal_id, $request->user())) {
            return $response;
        }

        return response()->json(['data' => $this->formatShort($short)]);
    }

    public function update(UpdateShortRequest $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $validated = $request->validated();
        if (array_key_exists('creator_user', $validated)) {
            $short->creator_user_id = $this->creatorId($validated['creator_user']);
            unset($validated['creator_user']);
        }

        if (! empty($validated['video_ref']) && $validated['video_ref'] !== $short->video_ref) {
            $this->assertVideoRefDoesNotExceed1080p($validated['video_ref']);
        }

        if (array_key_exists('related_content', $validated)) {
            $relatedUuid = $validated['related_content'];
            unset($validated['related_content']);
            $related = $this->resolveRelatedContent($relatedUuid, $short->canal_id);
            if ($related instanceof JsonResponse) {
                return $related;
            }
            $validated['related_content_id'] = $related?->id;
        }

        $short->fill($validated)->save();

        return response()->json(['data' => $this->formatShort($short)]);
    }

    public function destroy(Request $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $short->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    public function restore(Request $request, string $uuid): JsonResponse
    {
        $short = Content::withoutGlobalScope(PublishedScope::class)
            ->onlyTrashed()
            ->where('type', 'short')
            ->where('uuid', $uuid)
            ->firstOrFail();

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $short->restore();

        return response()->json(['data' => $this->formatShort($short)]);
    }

    public function activate(Request $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $short->update(['is_published' => true]);

        return response()->json(['data' => ['is_published' => true]]);
    }

    public function deactivate(Request $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $short->update(['is_published' => false]);

        return response()->json(['data' => ['is_published' => false]]);
    }

    /**
     * Reordena o feed de shorts pelo array de UUIDs recebido.
     * Posição no array determina feed_order (índice * 10).
     * Shorts não incluídos no array mantêm seu feed_order atual.
     */
    public function reorder(Request $request): JsonResponse
    {
        $request->validate([
            'ids' => ['required', 'array', 'min:1'],
            'ids.*' => ['required', 'string'],
        ]);

        $ids = $request->input('ids');

        $shorts = Content::withoutGlobalScope(PublishedScope::class)
            ->where('type', 'short')
            ->whereIn('uuid', $ids)
            ->get()
            ->keyBy('uuid');

        if ($shorts->count() !== \count($ids)) {
            return response()->json([
                'error' => [
                    'code' => 'VALIDATION_ERROR',
                    'message' => 'Um ou mais IDs não correspondem a shorts existentes.',
                    'details' => null,
                ],
            ], 422);
        }

        // Reorder mexe em vários shorts de uma vez só — cada um precisa ser
        // escrivível pelo ator; um só fora do canal permitido barra a
        // operação inteira (não reordena parcialmente).
        $user = $request->user();
        if (! $user->isSuperAdmin()) {
            $canaisPermitidos = $user->canais()->pluck('canais.id')->all();
            $foraDoCanal = $shorts->contains(fn (Content $short) => ! \in_array($short->canal_id, $canaisPermitidos, true));

            if ($foraDoCanal) {
                return $this->canalWriteForbidden();
            }
        }

        DB::transaction(function () use ($ids, $shorts): void {
            foreach ($ids as $position => $uuid) {
                $shorts[$uuid]->update(['feed_order' => ($position + 1) * 10]);
            }
        });

        return response()->json(['data' => ['reordered' => \count($ids)]]);
    }

    /**
     * Faz upload do arquivo de vídeo para o provider de vídeo ativo.
     * Valida formato, proporção 9:16 e duração máxima via ffprobe.
     */
    public function uploadVideo(Request $request, string $uuid): JsonResponse
    {
        if (! app()->bound(VideoUploadProvider::class)) {
            return response()->json([
                'error' => [
                    'code' => 'VIDEO_UPLOAD_UNAVAILABLE',
                    'message' => 'Upload de vídeo não disponível — o provedor de vídeo ativo não suporta upload.',
                    'details' => null,
                ],
            ], 501);
        }

        $request->validate([
            'video' => ['required', 'file', 'mimes:mp4,mov,webm,avi', 'max:512000'],
        ]);

        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        /** @var UploadedFile $file */
        $file = $request->file('video');

        $this->validateVideoSpecs($file);

        $tmpPath = $file->storeAs('tmp/shorts', $uuid.'.'.$file->getClientOriginalExtension(), 'local');
        $absolutePath = Storage::disk('local')->path($tmpPath);
        $downscaledPath = $this->downscaleTo1080pIfNeeded($absolutePath, $uuid);

        try {
            $guid = app(VideoUploadProvider::class)->createAndUpload($downscaledPath ?? $absolutePath, $short->title);
        } finally {
            Storage::disk('local')->delete($tmpPath);
            if ($downscaledPath !== null && is_file($downscaledPath)) {
                unlink($downscaledPath);
            }
        }

        $short->update(['video_ref' => $guid]);

        $videoInfo = $this->playback->getVideoInfo($guid);

        return response()->json([
            'data' => [
                'video_ref' => $guid,
                'status' => $videoInfo?->status,
                'stream_url' => $this->playback->resolvePreviewUrl($guid, 'short'),
            ],
        ]);
    }

    /**
     * Upload de thumbnail do short.
     */
    public function uploadThumbnail(Request $request, string $uuid): JsonResponse
    {
        $request->validate([
            'image' => ['required', 'image', 'mimes:jpeg,jpg,png,webp', 'max:5120'],
        ]);

        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanWriteToCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $old = $short->getRawOriginal('thumbnail_url');
        if (PublicStorageUrl::isManagedFile($old)) {
            Storage::disk('public')->delete($old);
        }

        $path = $request->file('image')->store("images/shorts/{$uuid}", 'public');

        $short->update(['thumbnail_url' => $path]);

        return response()->json(['data' => ['thumbnail_url' => $short->thumbnail_url]]);
    }

    /**
     * Preview do short — retorna URL de playback mesmo se não publicado.
     */
    public function preview(Request $request, string $uuid): JsonResponse
    {
        $short = $this->resolveShort($uuid);

        if ($response = $this->assertCanReadCanal($short->canal_id, $request->user())) {
            return $response;
        }

        $streamUrl = $short->video_ref
            ? $this->playback->resolvePreviewUrl($short->video_ref, 'short')
            : null;

        $videoInfo = null;
        if ($short->video_ref) {
            try {
                $videoInfo = $this->playback->getVideoInfo($short->video_ref);
            } catch (\Throwable) {
                // Provider pode estar indisponível; preview continua com URL
            }
        }

        return response()->json([
            'data' => [
                ...$this->formatShort($short),
                'stream_url' => $streamUrl,
                'video_status' => $videoInfo?->status,
                'video_metadata' => [
                    'width' => $videoInfo?->width,
                    'height' => $videoInfo?->height,
                    'duration' => $videoInfo?->durationSeconds,
                ],
            ],
        ]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function resolveShort(string $uuid): Content
    {
        return Content::withoutGlobalScope(PublishedScope::class)
            ->where('type', 'short')
            ->where('uuid', $uuid)
            ->firstOrFail();
    }

    /**
     * Resolve o uuid de "related_content" pro Content real, recusando (422)
     * um conteúdo que não existe ou pertence a outro canal — mesmo
     * princípio de resolveCanalForWrite: o ator nunca deve conseguir ligar
     * um short a um conteúdo fora do canal que ele administra.
     */
    private function resolveRelatedContent(?string $relatedUuid, int $canalId): Content|JsonResponse|null
    {
        if ($relatedUuid === null) {
            return null;
        }

        $related = Content::withoutGlobalScope(PublishedScope::class)
            ->where('uuid', $relatedUuid)
            ->first();

        if ($related === null || $related->canal_id !== $canalId) {
            return response()->json([
                'error' => [
                    'code' => 'VALIDATION_ERROR',
                    'message' => 'Conteúdo relacionado não encontrado neste canal.',
                    'details' => null,
                ],
            ], 422);
        }

        return $related;
    }

    /**
     * Valida que o vídeo tem proporção 9:16 e no máximo 30 segundos via ffprobe.
     * Lança ValidationException se uma regra não for aceita.
     */
    private function validateVideoSpecs(UploadedFile $file): void
    {
        $path = $file->getPathname();
        $output = shell_exec(
            'ffprobe -v error -select_streams v:0 -show_entries stream=width,height,duration -of csv=p=0 '.escapeshellarg($path).' '.$this->nullRedirect()
        );

        if ($output === null || trim($output) === '') {
            // ffprobe não conseguiu ler — aceita com aviso (formato pode ser válido)
            return;
        }

        [$width, $height, $duration] = array_pad(explode(',', trim($output)), 3, null);
        $width = (int) $width;
        $height = (int) $height;
        $duration = (float) $duration;

        if ($width <= 0 || $height <= 0) {
            return;
        }

        if ($duration > 30.0) {
            throw ValidationException::withMessages([
                'video' => 'O vídeo deve ter no máximo 30 segundos. Duração detectada: '.round($duration, 1).'s.',
            ]);
        }

        $ratio = $width / $height;
        // 9:16 = 0.5625 — tolerância de ±5%
        if ($ratio < 0.50 || $ratio > 0.62) {
            throw ValidationException::withMessages([
                'video' => 'O vídeo deve ter proporção 9:16 (vertical). Proporção detectada: '.$width.'x'.$height.'.',
            ]);
        }

        // Resolução acima de 1080p não é rejeitada aqui — ver downscaleTo1080pIfNeeded():
        // o playback dos Shorts nunca deve passar de 1080p, mas a fonte enviada pode.
    }

    /**
     * O playback dos Shorts nunca deve passar de 1080p. Em vez de rejeitar uma fonte
     * maior (2K/4K), reduz localmente via ffmpeg antes do envio ao provider — o vídeo
     * dura no máximo 30s (já validado em validateVideoSpecs), então o transcode é
     * rápido o bastante pra rodar de forma síncrona dentro da própria requisição.
     * Retorna o caminho do arquivo reduzido, ou null se o vídeo já está em 1080p (ou
     * abaixo), ou se o ffprobe/ffmpeg não conseguiu processar — nesses casos o
     * arquivo original segue para upload sem alteração, sem bloquear o admin.
     */
    private function downscaleTo1080pIfNeeded(string $absolutePath, string $uuid): ?string
    {
        $probe = shell_exec(
            'ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 '.escapeshellarg($absolutePath).' '.$this->nullRedirect()
        );

        if ($probe === null || trim($probe) === '') {
            return null;
        }

        [$width, $height] = array_pad(explode(',', trim($probe)), 2, null);
        $width = (int) $width;
        $height = (int) $height;

        if ($width <= 0 || $height <= 0 || max($width, $height) <= 1920) {
            return null;
        }

        $outputPath = Storage::disk('local')->path('tmp/shorts/'.$uuid.'-1080p.mp4');
        // Vídeo vertical (9:16, já validado): trava o lado maior em 1920, o outro lado
        // acompanha proporcionalmente (-2 arredonda pro múltiplo de 2 que o H.264 exige).
        $scale = $width >= $height ? 'scale=1920:-2' : 'scale=-2:1920';

        shell_exec(sprintf(
            'ffmpeg -y -i %s -vf %s -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 128k -movflags +faststart %s 2>&1',
            escapeshellarg($absolutePath),
            escapeshellarg($scale),
            escapeshellarg($outputPath)
        ));

        return is_file($outputPath) ? $outputPath : null;
    }

    /**
     * `shell_exec` só captura stdout — o redirect de stderr aqui é cosmético
     * (evita ruído no log), mas `2>/dev/null` faz o comando inteiro falhar em
     * silêncio no Windows (cmd.exe não reconhece o caminho): o processo nem
     * roda e o retorno vira null, disfarçado de "ffprobe não leu o arquivo".
     */
    private function nullRedirect(): string
    {
        return PHP_OS_FAMILY === 'Windows' ? '2>NUL' : '2>/dev/null';
    }

    /**
     * Shorts não podem passar de 1080p no playback — resoluções menores (720p, 480p...)
     * são aceitas normalmente, só o teto é travado. Tolerância até 1920 no maior lado
     * cobre o padding de macroblocos que alguns encoders aplicam (ex.: 1080 → 1088).
     */
    private function assertResolutionDoesNotExceed1080p(int $width, int $height): void
    {
        $maiorLado = max($width, $height);

        if ($maiorLado > 1920) {
            throw ValidationException::withMessages([
                'video' => 'O vídeo não pode passar de 1080p. Resolução detectada: '.$width.'x'.$height.'.',
            ]);
        }
    }

    /**
     * Valida a resolução de um video_ref já existente no provider (ex.: vinculado
     * manualmente, sem passar por uploadVideo/ffprobe). Se o provider não devolver
     * metadados de dimensão, a validação é ignorada — não bloqueia por indisponibilidade.
     */
    private function assertVideoRefDoesNotExceed1080p(string $videoRef): void
    {
        try {
            $info = $this->playback->getVideoInfo($videoRef);
        } catch (\Throwable) {
            return;
        }

        if ($info?->width && $info?->height) {
            $this->assertResolutionDoesNotExceed1080p($info->width, $info->height);
        }
    }

    private function formatShort(Content $short): array
    {
        return [
            'id' => $short->uuid,
            'title' => $short->title,
            'synopsis' => $short->synopsis ?? '',
            'creator' => $short->creator,
            'creator_user' => $short->creatorUser?->uuid,
            'hashtags' => $short->hashtags ?? [],
            'thumbnail_url' => $short->thumbnail_url,
            'video_ref' => $short->video_ref,
            'is_published' => $short->is_published,
            'feed_order' => $short->feed_order,
            'canal' => $short->canal ? ['id' => $short->canal->uuid, 'name' => $short->canal->name] : null,
            // Lazy-load direto (não checa relationLoaded): ao contrário do
            // endpoint público, aqui não há motivo pra distinguir
            // "carregado explicitamente" — index() já eager-carrega pra
            // evitar N+1, os outros métodos são registro único.
            'related_content' => $short->relatedContent
                ? [
                    'id' => $short->relatedContent->uuid,
                    'title' => $short->relatedContent->title,
                    'type' => $short->relatedContent->type,
                    'thumbnail_url' => $short->relatedContent->thumbnail_url,
                ]
                : null,
            'deleted_at' => $short->deleted_at?->toIso8601String(),
            'updated_at' => $short->updated_at?->toIso8601String(),
        ];
    }

    private function creatorId(?string $uuid): ?int
    {
        if ($uuid === null) {
            return null;
        }
        $creator = User::query()->where('uuid', $uuid)
            ->whereNull('account_deleted_at')->where('is_banned', false)->first();
        if ($creator === null) {
            throw ValidationException::withMessages(['creator_user' => 'Perfil de criador indisponível.']);
        }

        return $creator->id;
    }
}
