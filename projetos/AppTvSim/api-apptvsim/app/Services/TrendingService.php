<?php

namespace App\Services;

use App\Models\Content;
use App\Models\ContentView;
use App\Models\Scopes\PublishedScope;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

class TrendingService
{
    /**
     * Retorna os conteúdos em tendência com score time-decay.
     *
     * Fórmula do score:
     *
     *   raw = views_24h  * 40
     *       + (views_7d - views_24h)  * 12
     *       + (views_30d - views_7d)  * 3
     *       + (total - views_30d)     * 0.5
     *
     *   score = raw / sqrt(log(age_days + 2))
     *
     * Pesos decrescentes por janela favorecem views recentes.
     * O divisor logarítmico aplica decay suave baseado na idade do conteúdo:
     * novos títulos em crescimento competem naturalmente com conteúdos
     * estabelecidos sem ser bloqueados pelo acúmulo histórico.
     *
     * @param  int  $minViewsThreshold  views mínimas em 30d para aparecer
     * @param  array<int>|null  $canalIds  restringe às views de content desses canais
     *                                     (editor/viewer no dashboard admin); null = sem filtro (super_admin)
     * @return Collection<int, array<string, mixed>>
     */
    public function trending(int $limit = 10, int $minViewsThreshold = 1, ?array $canalIds = null): Collection
    {
        $now = now();

        $cutoff24h = $now->copy()->subDay()->toDateString();
        $cutoff7d = $now->copy()->subDays(7)->toDateString();
        $cutoff30d = $now->copy()->subDays(30)->toDateString();

        // Agrega por content_id no banco (uma linha por conteúdo, não por view).
        // "total" (all-time) alimenta o peso 0.5 de views > 30d no score — não dá
        // pra filtrar a query por data sem perder essa janela do cálculo.
        $aggregated = ContentView::query()
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->selectRaw(
                'content_id, COUNT(*) as total, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_30d, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_7d, '.
                'SUM(CASE WHEN view_date >= ? THEN 1 ELSE 0 END) as views_24h',
                [$cutoff30d, $cutoff7d, $cutoff24h]
            )
            ->groupBy('content_id')
            ->get()
            ->keyBy('content_id');

        if ($aggregated->isEmpty()) {
            return collect();
        }

        // Busca os conteúdos correspondentes (excluindo shorts)
        $contents = Content::withoutGlobalScope(PublishedScope::class)
            ->whereIn('id', $aggregated->keys())
            ->where('is_published', true)
            ->where('type', '!=', 'short')
            ->get()
            ->keyBy('id');

        return $aggregated
            ->map(function ($row) use ($contents, $now, $minViewsThreshold) {
                $content = $contents->get($row->content_id);

                if (! $content) {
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

                $ageDays = max(0, $content->created_at?->diffInDays($now) ?? 0);

                $raw = $views24h * 40
                    + ($views7d - $views24h) * 12
                    + ($views30d - $views7d) * 3
                    + $viewsOld * 0.5;

                // log(age + 2): cresce lentamente → penalty suave para conteúdo antigo
                $ageFactor = sqrt(log($ageDays + 2));
                $score = $ageFactor > 0 ? round($raw / $ageFactor, 4) : $raw;

                return [
                    'content' => $this->formatContent($content),
                    'score' => $score,
                    'views_24h' => $views24h,
                    'views_7d' => $views7d,
                    'views_30d' => $views30d,
                    'total_views' => $total,
                ];
            })
            ->filter()
            ->sortByDesc('score')
            ->take($limit)
            ->values();
    }

    /**
     * Retorna top N conteúdos por total de views absolutas.
     *
     * @param  array<int>|null  $canalIds  restringe às views de content desses canais; null = sem filtro
     * @return Collection<int, array<string, mixed>>
     */
    public function topByViews(int $limit = 10, ?array $canalIds = null): Collection
    {
        $rows = ContentView::query()
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->select('content_id', DB::raw('COUNT(*) as total_views'))
            ->groupBy('content_id')
            ->orderByDesc('total_views')
            ->limit($limit)
            ->get();

        if ($rows->isEmpty()) {
            return collect();
        }

        $contentIds = $rows->pluck('content_id');
        $contents = Content::withoutGlobalScope(PublishedScope::class)
            ->whereIn('id', $contentIds)
            ->get()
            ->keyBy('id');

        return $rows->map(function ($row) use ($contents) {
            $content = $contents->get($row->content_id);

            if (! $content) {
                return null;
            }

            return [
                'content' => $this->formatContent($content),
                'total_views' => (int) $row->total_views,
            ];
        })->filter()->values();
    }

    private function formatContent(Content $content): array
    {
        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'type' => $content->type,
            'thumbnail_url' => $content->thumbnail_url,
            'release_year' => $content->release_year,
        ];
    }
}
