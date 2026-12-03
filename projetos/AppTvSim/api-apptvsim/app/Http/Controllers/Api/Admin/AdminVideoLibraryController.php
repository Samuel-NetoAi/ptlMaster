<?php

namespace App\Http\Controllers\Api\Admin;

use App\Contracts\Video\VideoLibraryItem;
use App\Contracts\Video\VideoLibraryProvider;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;

/**
 * Organização de vídeo: lista a biblioteca do provider ativo pra o admin
 * escolher o que já existe e vincular a Content/Episode/Short — nunca faz
 * upload (ver .specs/admin-apptvsim-video-provider-impacto.md).
 *
 * Só existe binding de VideoLibraryProvider para 'player_tvsim'. Sem binding,
 * index() responde 501 com mensagem clara em vez de deixar estourar um erro de
 * resolução genérico.
 */
class AdminVideoLibraryController extends Controller
{
    private const CONTENT_TYPE_LABEL = [
        'movie' => 'Filme',
        'series' => 'Série',
        'doc' => 'Documentário',
        'short' => 'Short',
        'miniseries' => 'Minissérie',
    ];

    public function index(Request $request): JsonResponse
    {
        if (! app()->bound(VideoLibraryProvider::class)) {
            return $this->unavailable();
        }

        $page = max((int) $request->input('page', 1), 1);
        $perPage = min(max((int) $request->input('per_page', 20), 1), 100);
        $search = $request->input('search');
        $search = is_string($search) && trim($search) !== '' ? trim($search) : null;

        $result = app(VideoLibraryProvider::class)
            ->listVideos($search, $perPage, ($page - 1) * $perPage);

        /** @var VideoLibraryItem[] $items */
        $items = $result['items'];
        $total = $result['total'];

        $ids = array_values(array_filter(array_map(fn (VideoLibraryItem $item) => $item->id, $items)));

        $contents = Content::withoutGlobalScope(PublishedScope::class)
            ->whereIn('video_ref', $ids)
            ->get(['uuid', 'title', 'type', 'video_ref', 'canal_id']);

        // with(season.content) — sem isso, o admin não tinha como saber a
        // qual série/temporada um vídeo já vinculado a um episódio pertence
        // (achado do usuário: "relacionar qual episódio é de qual série").
        // withoutGlobalScope no content aninhado: série ainda não publicada
        // não deve sumir do rótulo de vínculo.
        $episodes = Episode::with(['season' => fn ($query) => $query
            ->with(['content' => fn ($q) => $q->withoutGlobalScope(PublishedScope::class)])])
            ->whereIn('video_ref', $ids)
            ->get();

        $user = $request->user();
        $data = array_map(
            fn (VideoLibraryItem $item) => $this->formatItem($item, $contents, $episodes, $user),
            $items,
        );

        return response()->json([
            'data' => $data,
            'meta' => [
                'total' => $total,
                'per_page' => $perPage,
                'current_page' => $page,
                'last_page' => $total > 0 ? (int) ceil($total / $perPage) : 1,
            ],
        ]);
    }

    public function preview(string $id): JsonResponse
    {
        $previewUrl = app(VideoPlaybackProvider::class)->resolvePreviewUrl($id, 'movie');

        return response()->json(['data' => ['preview_url' => $previewUrl]]);
    }

    /**
     * @param  Collection<int, Content>  $contents
     * @param  Collection<int, Episode>  $episodes
     * @return array<string, mixed>
     */
    private function formatItem(VideoLibraryItem $item, Collection $contents, Collection $episodes, User $user): array
    {
        $linkedTo = [
            ...$contents->where('video_ref', $item->id)->map(fn (Content $c) => $this->canSeeCanal($c->canal_id, $user) ? [
                'type' => 'content',
                'uuid' => $c->uuid,
                'title' => $c->title,
                'context' => self::CONTENT_TYPE_LABEL[$c->type] ?? $c->type,
            ] : $this->restrictedLink('content'))->values()->all(),
            ...$episodes->where('video_ref', $item->id)->map(fn (Episode $e) => $this->canSeeCanal($e->canal_id, $user) ? [
                'type' => 'episode',
                'uuid' => $e->uuid,
                'title' => $e->title,
                'context' => trim(($e->season?->content?->title ?? 'série?')
                    .' T'.($e->season?->number ?? '?').'E'.$e->number),
            ] : $this->restrictedLink('episode'))->values()->all(),
        ];

        return [
            'id' => $item->id,
            'title' => $item->title,
            'status' => $item->status,
            'duration_seconds' => $item->durationSeconds,
            'width' => $item->width,
            'height' => $item->height,
            'poster_url' => $item->posterUrl,
            'created_at' => $item->createdAt,
            'organized' => $linkedTo !== [],
            'linked_to' => $linkedTo,
        ];
    }

    /**
     * Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
     * a biblioteca de vídeo é inerentemente cross-canal (é a lista bruta do
     * provider, sem canal_id próprio) — mas o `linked_to` que ela expõe
     * revelava título/uuid de conteúdo de qualquer canal pra qualquer admin,
     * mesmo um editor sem vínculo a esse canal via `admin_canal`.
     */
    private function canSeeCanal(int $canalId, User $user): bool
    {
        return $user->isSuperAdmin() || $user->canais()->where('canais.id', $canalId)->exists();
    }

    /**
     * @return array<string, mixed>
     */
    private function restrictedLink(string $type): array
    {
        return [
            'type' => $type,
            'uuid' => null,
            'title' => null,
            'context' => null,
            'restricted' => true,
        ];
    }

    private function unavailable(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'VIDEO_LIBRARY_UNAVAILABLE',
                'message' => 'Organização de vídeos não disponível — o provedor de vídeo ativo não suporta listagem de biblioteca.',
                'details' => null,
            ],
        ], 501);
    }
}
