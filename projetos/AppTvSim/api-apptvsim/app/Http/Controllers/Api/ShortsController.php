<?php

namespace App\Http\Controllers\Api;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\ShortFeedback;
use App\Models\ShortLike;
use App\Models\ShortReport;
use App\Models\User;
use App\Services\Shorts\ShortFeedPreferences;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ShortsController extends Controller
{
    public function __construct(
        private readonly VideoPlaybackProvider $provider,
    ) {}

    public function feed(Request $request): JsonResponse
    {
        $perPage = min(max((int) $request->query('per_page', $request->query('limit', 10)), 1), 50);
        $userId = $request->user()->id;

        // Mais recentes primeiro; o ID desempata cadastros no mesmo instante.
        $paginator = Content::query()
            ->where('type', 'short')
            ->where('is_published', true)
            ->whereNotNull('video_ref')
            ->where('video_ref', '!=', '')
            // Botão de segurança: o que o usuário dispensou ou denunciou
            // não volta pro feed dele.
            ->whereNotIn('id', ShortFeedback::query()
                ->where('user_id', $userId)
                ->where('interest', ShortFeedback::NOT_INTERESTED)
                ->select('content_id'))
            ->whereNotIn('id', ShortReport::query()
                ->where('reporter_id', $userId)
                ->select('content_id'))
            ->withCount(['shortLikes', 'contentViews', 'shortComments'])
            ->with(['shortLikes' => fn ($query) => $query->where('user_id', $userId), 'relatedContent', 'creatorUser'])
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->cursorPaginate($perPage, ['*'], 'cursor');

        // Rebaixa (sem remover) assunto/programa que a pessoa disse não curtir.
        $items = app(ShortFeedPreferences::class)->rank(collect($paginator->items()), $userId);

        return response()->json([
            'data' => $items->map(
                fn (Content $content) => $this->formatShort($content)
            )->values(),
            'meta' => [
                'next_cursor' => $paginator->nextCursor()?->encode(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function show(Request $request, string $contentId): JsonResponse
    {
        $content = $this->resolveShort($contentId);

        if ($content === null) {
            return $this->notFound();
        }

        // Route-model binding não carrega os relacionamentos que formatShort()
        // espera (feed() faz isso via withCount/with) — sem isso, likes_count e
        // user_liked viriam sempre zerados/false.
        $content->loadCount(['shortLikes', 'contentViews', 'shortComments']);
        $content->load([
            'shortLikes' => fn ($query) => $query->where('user_id', $request->user()->id),
            'relatedContent', 'creatorUser',
        ]);

        return response()->json(['data' => $this->formatShort($content)]);
    }

    public function toggleLike(Request $request, string $contentId): JsonResponse
    {
        $content = $this->resolveShort($contentId);

        if ($content === null) {
            return $this->notFound();
        }

        /** @var User $user */
        $user = $request->user();

        $existing = ShortLike::query()
            ->where('content_id', $content->id)
            ->where('user_id', $user->id)
            ->first();

        if ($existing !== null) {
            $existing->delete();
            $liked = false;
        } else {
            // createOrFirst é race-safe: em violação de unique
            // (content_id+user_id) retorna o registro existente em vez de 500.
            ShortLike::query()->createOrFirst([
                'content_id' => $content->id,
                'user_id' => $user->id,
            ]);
            $liked = true;
        }

        return response()->json([
            'data' => [
                'content_id' => $content->uuid,
                'liked' => $liked,
                'likes_count' => $content->shortLikes()->count(),
            ],
        ]);
    }

    public function registerView(Request $request, string $contentId): JsonResponse
    {
        $content = $this->resolveShort($contentId);

        if ($content === null) {
            return $this->notFound();
        }

        ContentView::record($content->id, $request->user()->id);

        return response()->json([
            'data' => [
                'content_id' => $content->uuid,
                'views_count' => $content->contentViews()->count(),
            ],
        ]);
    }

    private function formatShort(Content $content): array
    {
        $creator = $content->creatorUser;
        if ($creator?->account_deleted_at !== null || $creator?->is_banned) {
            $creator = null;
        }
        $durationSeconds = $content->duration_minutes !== null ? $content->duration_minutes * 60 : 0;

        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'synopsis' => $content->synopsis ?? '',
            'video_url' => $this->resolveVideoUrl($content),
            'thumbnail_url' => $content->thumbnail_url,
            'duration_seconds' => $durationSeconds,
            'likes_count' => $content->short_likes_count ?? 0,
            'views_count' => $content->content_views_count ?? 0,
            'comments_count' => $content->short_comments_count ?? 0,
            'user_liked' => $content->relationLoaded('shortLikes')
                ? $content->shortLikes->isNotEmpty()
                : false,
            'creator' => $creator?->name ?? $content->creator,
            'creator_profile' => $creator === null ? null : ['id' => $creator->uuid, 'name' => $creator->name, 'avatar_url' => $creator->avatar_url],
            'hashtags' => $content->hashtags ?? [],
            'related_content' => $this->formatRelatedContent($content),
        ];
    }

    private function formatRelatedContent(Content $content): ?array
    {
        if (! $content->relationLoaded('relatedContent') || $content->relatedContent === null) {
            return null;
        }

        $related = $content->relatedContent;

        return [
            'id' => $related->uuid,
            'title' => $related->title,
            'type' => $related->type,
            'thumbnail_url' => $related->thumbnail_url,
        ];
    }

    private function notFound(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'NOT_FOUND',
                'message' => 'Short não encontrado.',
                'details' => null,
            ],
        ], 404);
    }

    /**
     * Lookup manual em vez de route-model binding — ver comentário em
     * ContentController::show sobre a ordem de execução do SubstituteBindings
     * em relação a resolve.canal (auditoria #1 da spec de canais).
     */
    private function resolveShort(string $contentId): ?Content
    {
        $content = Content::query()->where('uuid', $contentId)->first();

        return $content !== null && $content->type === 'short' ? $content : null;
    }

    private function resolveVideoUrl(Content $content): string
    {
        return $this->provider->resolvePreviewUrl($content->video_ref, $content->type) ?? '';
    }
}
