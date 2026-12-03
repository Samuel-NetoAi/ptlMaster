<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreCommunityPostRequest;
use App\Models\Community;
use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use App\Services\CommunityTrendingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class CommunityPostController extends Controller
{
    public function __construct(private readonly CommunityTrendingService $trending) {}

    public function store(StoreCommunityPostRequest $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        if (! $community->hasActiveMember($user)) {
            return $this->forbidden();
        }

        $data = $request->validated();

        $post = CommunityPost::create([
            'community_id' => $community->id,
            'user_id' => $user->id,
            'body' => $data['body'] ?? null,
            'media_url' => $data['media_url'] ?? null,
            'media_type' => $data['media_type'] ?? null,
        ]);
        $post->setRelation('user', $user);

        return response()->json([
            'data' => $this->formatPost($post, $community->uuid, 0),
        ], 201);
    }

    public function index(Request $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        if (! $community->hasActiveMember($user)) {
            return $this->forbidden();
        }

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);

        $paginator = CommunityPost::query()
            ->where('community_id', $community->id)
            ->withCount('views')
            ->with(['user', 'repostContent' => fn ($query) => $query->withoutGlobalScope(PublishedScope::class)->withTrashed()])
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->cursorPaginate($perPage, ['*'], 'cursor');

        return response()->json([
            'data' => collect($paginator->items())->map(
                fn (CommunityPost $post) => $this->formatPost($post, $community->uuid, $post->views_count)
            ),
            'meta' => [
                'next_cursor' => $paginator->nextCursor()?->encode(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function trending(Request $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        if (! $community->hasActiveMember($user)) {
            return $this->forbidden();
        }

        $limit = min(max((int) $request->query('limit', 10), 1), 50);
        $results = $this->trending->trending($community->id, $limit);

        return response()->json([
            'data' => $results->map(fn ($r) => [
                'post' => $this->formatPost($r['post'], $community->uuid, $r['total_views']),
                'score' => $r['score'],
            ]),
        ]);
    }

    public function registerView(Request $request, string $communityId, string $postId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);
        $post = CommunityPost::query()->where('uuid', $postId)->firstOrFail();

        /** @var User $user */
        $user = $request->user();

        if (! $community->hasActiveMember($user)) {
            return $this->forbidden();
        }

        // Post da URL pode pertencer a outra comunidade — checar antes de qualquer
        // efeito colateral.
        if ($post->community_id !== $community->id) {
            return $this->notFound();
        }

        CommunityPostView::record($post->id, $user->id);

        return response()->json([
            'data' => [
                'post_id' => $post->uuid,
                'views_count' => $post->views()->count(),
            ],
        ]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    /**
     * Lookup manual em vez de route-model binding — mesmo motivo de
     * CommunityController::resolveCommunity (SubstituteBindings roda antes
     * de resolve.canal).
     */
    private function resolveCommunity(string $communityId): Community
    {
        return Community::query()->where('uuid', $communityId)->firstOrFail();
    }

    private function formatPost(CommunityPost $post, string $communityUuid, int $viewsCount): array
    {
        return [
            'id' => $post->uuid,
            'community_id' => $communityUuid,
            'user' => [
                'id' => $post->user->uuid,
                'name' => $post->user->name,
                'avatar_url' => $post->user->avatar_url,
            ],
            'body' => $post->body,
            'media_url' => $post->media_url,
            'media_type' => $post->media_type,
            'repost_of' => $post->content_id === null ? null : [
                'id' => $post->repostContent?->uuid,
                'title' => $post->repostContent?->title,
                'thumbnail_url' => $post->repostContent?->thumbnail_url,
                'type' => $post->repostContent?->type,
            ],
            'views_count' => $viewsCount,
            'created_at' => $post->created_at?->toIso8601String(),
        ];
    }

    private function forbidden(): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'FORBIDDEN', 'message' => 'Apenas membros da comunidade podem acessar este conteúdo.', 'details' => null],
        ], 403);
    }

    private function notFound(): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'NOT_FOUND', 'message' => 'Post não encontrado.', 'details' => null],
        ], 404);
    }
}
