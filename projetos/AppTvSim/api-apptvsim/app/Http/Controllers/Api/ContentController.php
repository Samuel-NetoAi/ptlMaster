<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\WatchlistItem;
use App\Models\WatchProgress;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ContentController extends Controller
{
    public function show(Request $request, string $contentId): JsonResponse
    {
        // Lookup manual em vez de route-model binding: SubstituteBindings
        // roda antes de qualquer middleware de rota na lista de prioridade
        // do Laravel (inclusive resolve.canal), então um binding implícito
        // resolveria o Content ANTES do CanalScope saber qual é o canal da
        // request — abrindo IDOR cross-canal. Buscar aqui dentro garante que
        // o scope já está correto (auditoria #1 da spec de canais).
        $content = Content::query()->where('uuid', $contentId)->firstOrFail();
        $content->loadMissing('seasons.episodes');

        $user = $request->user();
        $inWatchlist = false;
        $userProgress = null;

        if ($user !== null) {
            $inWatchlist = WatchlistItem::query()
                ->where('user_id', $user->id)
                ->where('content_id', $content->uuid)
                ->exists();

            $progress = WatchProgress::query()
                ->where('user_id', $user->id)
                ->where('content_id', $content->id)
                ->latest('updated_at')
                ->first();

            if ($progress !== null) {
                $userProgress = [
                    'episode_id' => $progress->episode?->uuid,
                    'position_seconds' => $progress->position_seconds,
                    'completed' => $progress->completed,
                    'revision' => $progress->revision,
                    'cleared' => $progress->cleared_at !== null,
                ];
            }
        }

        return response()->json(['data' => $this->formatDetail($content, $inWatchlist, $userProgress)]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function formatDetail(Content $content, bool $inWatchlist = false, ?array $userProgress = null): array
    {
        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'title_artwork_url' => $content->title_artwork_url,
            'type' => $content->type,
            'hero_image_url' => $content->banner_url ?? $content->thumbnail_url,
            'thumbnail_url' => $content->thumbnail_url,
            'synopsis' => $content->synopsis ?? '',
            'release_year' => $content->release_year,
            'is_premium' => $content->is_premium,
            'genres' => $content->genres ?? [],
            'cast' => $content->cast ?? [],
            'director' => $content->director,
            'participants' => $content->participants ?? [],
            'producers' => $content->producers ?? [],
            'rating_descriptors' => $content->rating_descriptors ?? [],
            'production_company' => $content->production_company,
            'rating_reason' => $content->rating_reason,
            'duration_minutes' => $content->duration_minutes,
            'rating' => $content->rating,
            'in_watchlist' => $inWatchlist,
            'user_progress' => $userProgress,
            'seasons' => $content->seasons->map(fn (Season $s) => $this->formatSeason($s))->values(),
        ];
    }

    private function formatSeason(Season $season): array
    {
        return [
            'id' => $season->uuid,
            'season_number' => $season->number,
            'title' => $season->title,
            'release_year' => $season->release_year,
            'episode_count' => $season->episodes->count(),
            'episodes' => $season->episodes->map(fn (Episode $e) => $this->formatEpisode($e))->values(),
        ];
    }

    private function formatEpisode(Episode $episode): array
    {
        return [
            'id' => $episode->uuid,
            'number' => $episode->number,
            'title' => $episode->title,
            'synopsis' => $episode->synopsis ?? '',
            'duration_minutes' => $episode->duration_minutes,
            'thumbnail_url' => $episode->thumbnail_url,
        ];
    }
}
