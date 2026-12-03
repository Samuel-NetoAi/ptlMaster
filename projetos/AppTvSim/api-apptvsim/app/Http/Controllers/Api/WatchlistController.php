<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\WatchlistItem;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WatchlistController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $items = WatchlistItem::query()
            ->where('user_id', $request->user()->id)
            ->with('content')
            ->latest('id')
            ->get()
            // Short tem feed próprio (ShortsController) e nunca deveria aparecer em
            // "Minha lista" — hoje não há como favoritar um short pelo app, mas um
            // registro pode ter sobrado de quando ele vazava pro catálogo genérico.
            ->filter(fn (WatchlistItem $item) => $item->content !== null && $item->content->type !== 'short')
            ->map(fn (WatchlistItem $item) => $this->formatEntry($item));

        return response()->json([
            'data' => $items->values()->all(),
            'meta' => [
                'next_cursor' => null,
                'has_more' => false,
                'total' => $items->count(),
            ],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $payload = $request->validate([
            'content_id' => ['required', 'string'],
        ]);

        $content = Content::where('uuid', $payload['content_id'])->first();

        if ($content === null) {
            return response()->json([
                'error' => [
                    'code' => 'NOT_FOUND',
                    'message' => 'Conteúdo não encontrado.',
                    'details' => null,
                ],
            ], 404);
        }

        // createOrFirst é race-safe: em violação de unique (user_id+content_id)
        // retorna o registro existente em vez de 500 (duplo-tap/retry de rede).
        $item = WatchlistItem::query()->createOrFirst([
            'user_id' => $request->user()->id,
            'content_id' => $payload['content_id'],
        ]);

        $item->setRelation('content', $content);

        return response()->json([
            'data' => $this->formatEntry($item),
        ]);
    }

    public function destroy(Request $request, string $contentId): JsonResponse
    {
        WatchlistItem::query()
            ->where('user_id', $request->user()->id)
            ->where('content_id', $contentId)
            ->delete();

        return response()->json([
            'data' => ['removed' => true],
        ]);
    }

    public function check(Request $request, string $contentId): JsonResponse
    {
        $inWatchlist = WatchlistItem::query()
            ->where('user_id', $request->user()->id)
            ->where('content_id', $contentId)
            ->exists();

        return response()->json([
            'data' => ['in_watchlist' => $inWatchlist],
        ]);
    }

    /**
     * @return array<string, mixed>
     */
    private function formatEntry(WatchlistItem $item): array
    {
        $content = $item->content;

        return [
            'id' => $item->uuid,
            'content_id' => $item->content_id,
            'added_at' => $item->created_at?->toIso8601String(),
            'content' => [
                'id' => $content->uuid,
                'title' => $content->title,
                'type' => $content->type,
                'thumbnail_url' => $content->thumbnail_url,
                'release_year' => $content->release_year,
                'duration_minutes' => $content->duration_minutes,
                'rating' => $content->rating,
                'is_premium' => $content->is_premium,
                'genres' => $content->genres ?? [],
            ],
        ];
    }
}
