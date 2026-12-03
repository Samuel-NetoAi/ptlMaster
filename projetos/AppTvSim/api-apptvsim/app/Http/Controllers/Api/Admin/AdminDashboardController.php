<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use App\Models\WatchProgress;
use App\Services\TrendingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

class AdminDashboardController extends Controller
{
    public function __construct(private readonly TrendingService $trending) {}

    /**
     * Achado crítico da auditoria de multi-tenancy (2026-08-06): nenhuma
     * query aqui filtrava por canal. `GET /admin/dashboard` é liberado pra
     * super_admin/editor/viewer, então um editor restrito a um único canal
     * (via `admin_canal`) enxergava, por esse endpoint, métricas agregadas
     * (usuários, views, Top 10) da plataforma inteira. Métricas de
     * conteúdo agora são restritas aos canais do ator; `users`/
     * `registrations_chart` são inerentemente globais (conta é global, não
     * há tabela de atividade-por-canal pra derivar isso) e por isso ficam
     * ausentes (null) pra quem não é super_admin, em vez de "inventar" uma
     * contagem por canal que a modelagem atual não sustenta.
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $canalIds = $user->isSuperAdmin() ? null : $user->canais()->pluck('canais.id')->all();

        return response()->json([
            'data' => [
                'users' => $user->isSuperAdmin() ? $this->userMetrics() : null,
                'content' => $this->contentMetrics($canalIds),
                'top_content' => $this->trending->topByViews(10, $canalIds),
                'trending' => $this->trending->trending(10, canalIds: $canalIds),
                'registrations_chart' => $user->isSuperAdmin() ? $this->registrationsChart(30) : null,
                'views_chart' => $this->viewsChart(30, $canalIds),
            ],
        ]);
    }

    // ── Métricas de usuários ──────────────────────────────────────────────────

    private function userMetrics(): array
    {
        $now = now();

        $total = User::where('is_admin', false)->count();

        // DAU/MAU via content_views (usuários que assistiram ≥30s)
        $dau = ContentView::query()
            ->where('view_date', '>=', $now->copy()->subDay()->toDateString())
            ->distinct()
            ->count('user_id');

        $mau = ContentView::query()
            ->where('view_date', '>=', $now->copy()->subDays(30)->toDateString())
            ->distinct()
            ->count('user_id');

        $newLast7d = User::where('is_admin', false)
            ->where('created_at', '>=', $now->copy()->subDays(7))
            ->count();

        $newLast30d = User::where('is_admin', false)
            ->where('created_at', '>=', $now->copy()->subDays(30))
            ->count();

        return [
            'total' => $total,
            'dau' => $dau,
            'mau' => $mau,
            'new_last_7d' => $newLast7d,
            'new_last_30d' => $newLast30d,
        ];
    }

    // ── Métricas de conteúdo ──────────────────────────────────────────────────

    /**
     * @param  array<int>|null  $canalIds
     */
    private function contentMetrics(?array $canalIds): array
    {
        // Minutos assistidos = soma de position_seconds de todos os progresses ativos
        $totalSeconds = WatchProgress::query()
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->sum('position_seconds');
        $totalMinutes = (int) round($totalSeconds / 60);

        $totalViews = ContentView::query()
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->count();

        $totalPublished = Content::withoutGlobalScope(PublishedScope::class)
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->where('is_published', true)
            ->whereNull('deleted_at')
            ->count();

        return [
            'total_minutes_watched' => $totalMinutes,
            'total_views' => $totalViews,
            'total_published' => $totalPublished,
        ];
    }

    // ── Gráfico de novos cadastros ────────────────────────────────────────────

    /**
     * Retorna contagem de novos usuários por dia nos últimos N dias.
     *
     * @return array<int, array{date: string, count: int}>
     */
    private function registrationsChart(int $days = 30): array
    {
        $since = now()->subDays($days)->startOfDay();

        $rows = User::where('is_admin', false)
            ->where('created_at', '>=', $since)
            ->select(DB::raw('DATE(created_at) as date'), DB::raw('COUNT(*) as count'))
            ->groupBy(DB::raw('DATE(created_at)'))
            ->orderBy('date')
            ->get()
            ->keyBy('date');

        return $this->fillDateSeries($days, $rows);
    }

    // ── Gráfico de visualizações ──────────────────────────────────────────────

    /**
     * Retorna total de views únicas por dia nos últimos N dias.
     *
     * @param  array<int>|null  $canalIds
     * @return array<int, array{date: string, count: int}>
     */
    private function viewsChart(int $days = 30, ?array $canalIds = null): array
    {
        $since = now()->subDays($days)->toDateString();

        $rows = ContentView::query()
            ->when($canalIds !== null, fn ($q) => $q->whereIn('canal_id', $canalIds))
            ->where('view_date', '>=', $since)
            ->select('view_date as date', DB::raw('COUNT(*) as count'))
            ->groupBy('view_date')
            ->orderBy('view_date')
            ->get()
            ->keyBy('date');

        return $this->fillDateSeries($days, $rows);
    }

    /**
     * Preenche uma série temporal diária com zeros para dias sem dados.
     *
     * @return array<int, array{date: string, count: int}>
     */
    private function fillDateSeries(int $days, Collection $rows): array
    {
        $result = [];

        for ($i = $days - 1; $i >= 0; $i--) {
            $date = now()->subDays($i)->toDateString();
            $result[] = [
                'date' => $date,
                'count' => (int) ($rows->get($date)?->count ?? 0),
            ];
        }

        return $result;
    }
}
