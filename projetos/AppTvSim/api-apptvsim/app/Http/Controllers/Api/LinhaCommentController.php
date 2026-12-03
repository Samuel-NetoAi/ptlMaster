<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\LinhaComment;
use App\Models\LinhaCommentLike;
use App\Models\LinhaCommentReport;
use App\Models\LinhaPost;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Comentários da Linha — mesmo padrão de ShortCommentController: respostas
 * de 1 nível, curtir comentário, denunciar, soft-delete com placeholder
 * quando o comentário apagado ainda tem respostas vivas.
 */
class LinhaCommentController extends Controller
{
    public function index(Request $request, string $postId): JsonResponse
    {
        $post = $this->resolvePost($postId);
        $user = $request->user();

        $comments = LinhaComment::query()
            ->withTrashed()
            ->where('linha_post_id', $post->id)
            ->whereNull('parent_id')
            // Comentário apagado só aparece (como placeholder) se ainda tiver
            // respostas vivas — senão some da listagem normalmente.
            ->where(fn ($q) => $q->whereNull('deleted_at')->orWhereHas('replies'))
            ->withCount(['likes', 'replies'])
            ->with([
                'author',
                'likes' => fn ($query) => $query->where('user_id', $user->id),
                'replies' => fn ($query) => $query
                    ->withCount('likes')
                    ->with([
                        'author',
                        'likes' => fn ($likes) => $likes->where('user_id', $user->id),
                    ]),
            ])
            ->latest('created_at')
            ->get();

        return response()->json([
            'data' => $comments->map(fn (LinhaComment $comment) => $this->formatComment($comment))->values(),
            'meta' => [
                'total' => $comments->count(),
            ],
        ]);
    }

    public function store(Request $request, string $postId): JsonResponse
    {
        $post = $this->resolvePost($postId);

        /** @var User $user */
        $user = $request->user();

        $payload = $request->validate([
            'body' => ['required', 'string', 'max:1000'],
            'parent_comment_id' => ['nullable', 'string'],
        ]);

        $parent = null;
        if (! empty($payload['parent_comment_id'])) {
            $parent = LinhaComment::query()
                ->where('uuid', $payload['parent_comment_id'])
                ->where('linha_post_id', $post->id)
                ->first();

            if ($parent === null) {
                return response()->json([
                    'error' => [
                        'code' => 'NOT_FOUND',
                        'message' => 'Comentário pai não encontrado.',
                        'details' => null,
                    ],
                ], 404);
            }

            if ($parent->parent_id !== null) {
                return response()->json([
                    'error' => [
                        'code' => 'VALIDATION_ERROR',
                        'message' => 'Só é permitido responder a comentários principais.',
                        'details' => [
                            'parent_comment_id' => ['Só é permitido responder a comentários principais.'],
                        ],
                    ],
                ], 422);
            }
        }

        $comment = LinhaComment::query()->create([
            'linha_post_id' => $post->id,
            'user_id' => $user->id,
            'parent_id' => $parent?->id,
            'body' => trim($payload['body']),
        ]);

        $comment->loadCount(['likes', 'replies'])->load(['author', 'likes']);

        return response()->json([
            'data' => $this->formatComment($comment),
        ], 201);
    }

    public function toggleLike(Request $request, string $commentId): JsonResponse
    {
        $comment = $this->resolveComment($commentId);

        /** @var User $user */
        $user = $request->user();

        $existing = LinhaCommentLike::query()
            ->where('linha_comment_id', $comment->id)
            ->where('user_id', $user->id)
            ->first();

        if ($existing !== null) {
            $existing->delete();
            $liked = false;
        } else {
            // createOrFirst é race-safe: em violação de unique
            // (linha_comment_id+user_id) retorna o registro existente em vez de 500.
            LinhaCommentLike::query()->createOrFirst([
                'linha_comment_id' => $comment->id,
                'user_id' => $user->id,
            ]);
            $liked = true;
        }

        return response()->json([
            'data' => [
                'comment_id' => $comment->uuid,
                'liked' => $liked,
                'likes_count' => $comment->likes()->count(),
            ],
        ]);
    }

    public function report(Request $request, string $commentId): JsonResponse
    {
        $comment = $this->resolveComment($commentId);

        /** @var User $user */
        $user = $request->user();

        if ($comment->user_id === $user->id) {
            return response()->json([
                'error' => [
                    'code' => 'FORBIDDEN',
                    'message' => 'Você não pode denunciar seu próprio comentário.',
                    'details' => null,
                ],
            ], 403);
        }

        $payload = $request->validate([
            'reason' => ['required', 'string', 'in:spam,offensive,harassment,other'],
        ]);

        // createOrFirst é race-safe: em violação de unique
        // (reporter_id+comment_id) retorna o registro existente em vez de 500.
        LinhaCommentReport::query()->createOrFirst(
            ['reporter_id' => $user->id, 'comment_id' => $comment->id],
            ['linha_post_id' => $comment->linha_post_id, 'reason' => $payload['reason']],
        );

        return response()->json([
            'data' => [
                'comment_id' => $comment->uuid,
                'reported' => true,
            ],
        ]);
    }

    public function destroy(Request $request, string $commentId): JsonResponse
    {
        $comment = $this->resolveComment($commentId);

        /** @var User $user */
        $user = $request->user();

        if ($comment->user_id !== $user->id) {
            return response()->json([
                'error' => [
                    'code' => 'FORBIDDEN',
                    'message' => 'Você só pode apagar seus próprios comentários.',
                    'details' => null,
                ],
            ], 403);
        }

        $commentId = $comment->uuid;
        $comment->delete();

        return response()->json([
            'data' => [
                'comment_id' => $commentId,
                'deleted' => true,
            ],
        ]);
    }

    /**
     * Lookup manual em vez de route-model binding — SubstituteBindings roda
     * antes de resolve.canal na ordem de prioridade do Laravel; um binding
     * implícito resolveria o LinhaPost/LinhaComment antes do CanalScope
     * saber qual é o canal da request, abrindo IDOR cross-canal (mesmo
     * achado que motivou o fix de ShortCommentController em 2026-08-06).
     */
    private function resolvePost(string $postId): LinhaPost
    {
        return LinhaPost::query()->where('uuid', $postId)->firstOrFail();
    }

    private function resolveComment(string $commentId): LinhaComment
    {
        return LinhaComment::query()->where('uuid', $commentId)->firstOrFail();
    }

    /**
     * @return array<string, mixed>
     */
    private function formatComment(LinhaComment $comment): array
    {
        if ($comment->trashed()) {
            return [
                'id' => $comment->uuid,
                'body' => null,
                'is_deleted' => true,
                'parent_comment_id' => $comment->parent?->uuid,
                'created_at' => $comment->created_at?->toIso8601String(),
                'likes_count' => 0,
                'user_liked' => false,
                'replies_count' => $comment->replies_count ?? 0,
                'author' => null,
                'can_delete' => false,
                'replies' => $comment->relationLoaded('replies')
                    ? $comment->replies->map(fn (LinhaComment $reply) => $this->formatComment($reply))->values()
                    : [],
            ];
        }

        return [
            'id' => $comment->uuid,
            'body' => $comment->body,
            'is_deleted' => false,
            'parent_comment_id' => $comment->parent?->uuid,
            'created_at' => $comment->created_at?->toIso8601String(),
            'likes_count' => $comment->likes_count ?? $comment->likes()->count(),
            'user_liked' => $comment->relationLoaded('likes')
                ? $comment->likes->isNotEmpty()
                : false,
            'replies_count' => $comment->replies_count ?? 0,
            'author' => [
                'id' => $comment->author->uuid,
                'name' => $comment->author->name,
                'avatar_url' => $comment->author->avatar_url,
            ],
            'can_delete' => auth()->id() === $comment->user_id,
            'replies' => $comment->relationLoaded('replies')
                ? $comment->replies->map(fn (LinhaComment $reply) => $this->formatComment($reply))->values()
                : [],
        ];
    }
}
