<?php

namespace App\Http\Controllers;

use App\Models\Content;
use Illuminate\Http\JsonResponse;
use Illuminate\View\View;

class ContentShareController extends Controller
{
    private function published(string $uuid): Content
    {
        return Content::query()
            ->where('uuid', $uuid)
            ->where('is_published', true)
            ->whereIn('type', ['movie', 'series'])
            ->whereHas('canal', fn ($query) => $query->where('is_active', true)->where('visibility', 'public'))
            ->with('canal')
            ->firstOrFail();
    }

    public function link(string $uuid): JsonResponse
    {
        $content = $this->published($uuid);

        return response()->json(['data' => [
            'url' => url("/c/{$content->canal->slug}/content/{$content->uuid}"),
        ]]);
    }

    public function show(string $canalSlug, string $uuid): View
    {
        $content = $this->published($uuid);
        abort_unless($content->canal->slug === $canalSlug, 404);

        return view('content.share', [
            'title' => $content->title,
            'description' => $content->synopsis ?? '',
            'thumbnailUrl' => $content->thumbnail_url,
            'canalName' => $content->canal->name,
            'canonicalUrl' => url("/c/{$canalSlug}/content/{$content->uuid}"),
        ]);
    }
}
