<?php

namespace App\Http\Controllers\Api;

use App\Contracts\Video\ResolvesPlaybackSource;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\Episode;
use App\Services\Video\PlaybackRefreshLimiter;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PlaybackController extends Controller
{
    public function __construct(
        private readonly VideoPlaybackProvider $provider,
        private readonly PlaybackRefreshLimiter $refreshLimiter,
    ) {}

    public function movieUrl(Request $request, string $contentId): JsonResponse
    {
        $payload = $request->validate([
            'quality' => ['sometimes', 'string', 'in:auto,1080p,720p,480p,360p'],
            // Opcional e aditivo: pedir URL nova (ex.: a anterior expirou).
            'refresh' => ['sometimes', 'boolean'],
        ]);

        $content = Content::query()->where('uuid', $contentId)->firstOrFail();

        return response()->json([
            'data' => $this->buildPayload(
                request: $request,
                sourceVideoId: $content->video_ref,
                contentType: $content->type,
                quality: $payload['quality'] ?? 'auto',
                refresh: (bool) ($payload['refresh'] ?? false),
            ),
        ]);
    }

    public function episodeUrl(Request $request, string $contentId, string $episodeId): JsonResponse
    {
        $payload = $request->validate([
            'quality' => ['sometimes', 'string', 'in:auto,1080p,720p,480p,360p'],
            // Opcional e aditivo: pedir URL nova (ex.: a anterior expirou).
            'refresh' => ['sometimes', 'boolean'],
        ]);

        $content = Content::query()->where('uuid', $contentId)->firstOrFail();
        $episode = Episode::query()
            ->where('uuid', $episodeId)
            ->whereHas('season', fn ($query) => $query->where('content_id', $content->id))
            ->firstOrFail();

        return response()->json([
            'data' => $this->buildPayload(
                request: $request,
                sourceVideoId: $episode->video_ref,
                contentType: $content->type,
                quality: $payload['quality'] ?? 'auto',
                refresh: (bool) ($payload['refresh'] ?? false),
            ),
        ]);
    }

    private function buildPayload(
        Request $request,
        ?string $sourceVideoId,
        string $contentType,
        string $quality,
        bool $refresh,
    ): array {
        if ($refresh) {
            $this->throttleRefresh($request, $sourceVideoId);
        }

        // Validade efetiva da URL entregue (emissão do token + TTL), não
        // "agora + TTL": uma URL vinda do cache pode estar perto de expirar.
        if ($this->provider instanceof ResolvesPlaybackSource) {
            $source = $this->provider->resolvePlaybackSource($sourceVideoId, $contentType, $quality, $refresh);
            $streamUrl = $source->url;
            $expiresAt = $source->expiresAt;
        } else {
            $streamUrl = $this->provider->resolvePlaybackUrl($sourceVideoId, $contentType, $quality);
            $expiresAt = null;
        }

        // Sem validade conhecida (demo/provider legado): comportamento anterior.
        // O campo continua string ISO 8601 obrigatória (o app faz parse dele).
        $expiresAt ??= CarbonImmutable::now()->addMinutes((int) config('playback.signed_url_ttl_minutes'));

        return [
            'stream_url' => $streamUrl,
            'expires_at' => $expiresAt->toIso8601String(),
            'drm_token' => null,
            'subtitles' => [],
        ];
    }

    /** Limite por usuário + vídeo, antes de qualquer chamada ao Player. */
    private function throttleRefresh(Request $request, ?string $sourceVideoId): void
    {
        $this->refreshLimiter->admit($request->user()->getAuthIdentifier(), $sourceVideoId);
    }
}
