<?php

namespace App\Services;

use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Models\Scopes\PublishedScope;
use Illuminate\Support\Collection;

class CommunityTrendingService
{
    /**
     * Mesma fórmula de score do TrendingService, escopada por comunidade:
     *
     *   raw = views_24h * 40 + (views_7d - views_24h) * 12
     *       + (views_30d - views_7d) * 3 + (total - views_30d) * 0.5
     *   score = raw / sqrt(log(age_days + 2))
     *
     * @return Collection<int, array<string, mixed>>
     */
    public function trending(int $communityId, int $limit = 10, int $minViewsThreshold = 1): Collection
    {
        $now = now();
        $cutoff24h = $now->copy()->subDay()->toDateString();
        $cutoff7d = $now->copy()->subDays(7)->toDateString();
        $cutoff30d = $now->copy()->subDays(30)->toDateString();

        $postIds = CommunityPost::where('community_id', $communityId)->pluck('id');

        if ($postIds->isEmpty()) {
            return collect();
        }

        $aggregated = CommunityPostView::query()
            ->whereIn('community_post_id', $postIds)
            ->selectRaw(
                'community_post_id, COUNT(*) as total, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_30d, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_7d, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_24h',
                [$cutoff30d, $cutoff7d, $cutoff24h]
            )
            ->groupBy('community_post_id')
            ->get()
            ->keyBy('community_post_id');

        if ($aggregated->isEmpty()) {
            return collect();
        }

        $posts = CommunityPost::whereIn('id', $aggregated->keys())
            ->with(['user', 'repostContent' => fn ($query) => $query->withoutGlobalScope(PublishedScope::class)->withTrashed()])
            ->get()
            ->keyBy('id');

        return $aggregated
            ->map(function ($row) use ($posts, $now, $minViewsThreshold) {
                $post = $posts->get($row->community_post_id);

                if (! $post) {
                    return null;
                }

                $total = (int) $row->total;
                $views30d = (int) $row->views_30d;
                $views7d = (int) $row->views_7d;
                $views24h = (int) $row->views_24h;
                $viewsOld = max(0, $total - $views30d);

                if ($views30d < $minViewsThreshold) {
                    return null;
                }

                $ageDays = max(0, $post->created_at?->diffInDays($now) ?? 0);
                $raw = $views24h * 40 + ($views7d - $views24h) * 12 + ($views30d - $views7d) * 3 + $viewsOld * 0.5;
                $ageFactor = sqrt(log($ageDays + 2));
                $score = $ageFactor > 0 ? round($raw / $ageFactor, 4) : $raw;

                return [
                    'post' => $post,
                    'score' => $score,
                    'total_views' => $total,
                ];
            })
            ->filter()
            ->sortByDesc('score')
            ->take($limit)
            ->values();
    }
}
