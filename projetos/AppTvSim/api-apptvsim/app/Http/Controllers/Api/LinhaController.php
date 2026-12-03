<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\LinhaPost;
use App\Models\LinhaPostLike;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class LinhaController extends Controller
{
    public function feed(Request $request): JsonResponse
    {
        $userId = $request->user()->id;
        $perPage = min(max((int) $request->query('per_page', $request->query('limit', 10)), 1), 50);

        $paginator = LinhaPost::query()
            ->withCount(['likes', 'comments'])
            ->with(['likes' => fn ($q) => $q->where('user_id', $userId)])
            ->orderByDesc('created_at')
            ->orderByDesc('id')
            ->cursorPaginate($perPage, ['*'], 'cursor');

        return response()->json([
            'data' => collect($paginator->items())->map(
                fn (LinhaPost $post) => $this->formatPost($post)
            ),
            'meta' => [
                'next_cursor' => $paginator->nextCursor()?->encode(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function toggleLike(Request $request, string $postId): JsonResponse
    {
        // Lookup manual em vez de route-model binding — SubstituteBindings
        // roda antes de resolve.canal na ordem de prioridade do Laravel,
        // então um binding implícito resolveria o LinhaPost antes do
        // CanalScope saber qual é o canal da request (mesmo padrão de
        // ContentController::show/ShortsController::resolveShort).
        $post = LinhaPost::query()->where('uuid', $postId)->firstOrFail();

        /** @var User $user */
        $user = $request->user();

        $existing = LinhaPostLike::query()
            ->where('linha_post_id', $post->id)
            ->where('user_id', $user->id)
            ->first();

        if ($existing !== null) {
            $existing->delete();
            $liked = false;
        } else {
            // createOrFirst é race-safe: em violação de unique retorna o
            // registro existente em vez de 500 (double-tap/retry de rede).
            LinhaPostLike::query()->createOrFirst([
                'linha_post_id' => $post->id,
                'user_id' => $user->id,
            ]);
            $liked = true;
        }

        return response()->json([
            'data' => [
                'post_id' => $post->uuid,
                'liked' => $liked,
                'likes_count' => $post->likes()->count(),
            ],
        ]);
    }

    private function formatPost(LinhaPost $post): array
    {
        return [
            'id' => $post->uuid,
            'author_name' => $post->author_name,
            'author_avatar_url' => $post->author_avatar_url,
            'body' => $post->body,
            'media_url' => $post->media_url,
            'media_type' => $post->media_type,
            'likes_count' => $post->likes_count,
            'user_liked' => $post->likes->isNotEmpty(),
            'comments_count' => $post->comments_count,
            'created_at' => $post->created_at?->toIso8601String(),
        ];
    }
}
