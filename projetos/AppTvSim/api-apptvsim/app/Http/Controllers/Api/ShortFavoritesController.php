<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\WatchlistItem;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Favoritos privados: usa a coleção já isolada por usuário/canal, sem mudar likes. */
class ShortFavoritesController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $ids = WatchlistItem::query()->where('user_id', $request->user()->id)
            ->whereHas('content', fn ($query) => $query->where('type', 'short'))
            ->orderBy('id')->pluck('content_id');

        return response()->json(['data' => $ids, 'meta' => ['favorites_version' => 1]]);
    }

    public function store(Request $request, string $contentId): JsonResponse
    {
        $content = Content::query()->where('uuid', $contentId)->where('type', 'short')->firstOrFail();
        WatchlistItem::query()->createOrFirst(['user_id' => $request->user()->id, 'content_id' => $content->uuid]);

        return response()->json(['data' => ['favorite' => true]]);
    }

    public function destroy(Request $request, string $contentId): JsonResponse
    {
        // Permite remover também short despublicado/excluído, sempre no canal atual.
        WatchlistItem::query()->where('user_id', $request->user()->id)->where('content_id', $contentId)
            ->whereHas('content', fn ($query) => $query->withoutGlobalScope(PublishedScope::class)->withTrashed()->where('type', 'short'))
            ->delete();

        return response()->json(['data' => ['favorite' => false]]);
    }
}
