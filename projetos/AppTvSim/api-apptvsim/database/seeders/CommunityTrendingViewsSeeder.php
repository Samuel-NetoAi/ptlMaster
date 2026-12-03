<?php

namespace Database\Seeders;

use App\Models\Canal;
use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Support\CanalContext;
use Illuminate\Database\Seeder;

/**
 * Popula community_post_views pros posts do CommunitySeeder terem o que
 * mostrar em GET /communities/{id}/posts/trending (CommunityTrendingService
 * exige pelo menos 1 view nos últimos 30 dias por post) — sem isso a aba
 * Tendência de cada comunidade fica sempre vazia mesmo com posts existindo.
 * Roda depois do CommunitySeeder: php artisan db:seed --class=CommunityTrendingViewsSeeder
 */
class CommunityTrendingViewsSeeder extends Seeder
{
    public function run(): void
    {
        // community_post_views é escopada por canal_id desde a Fase 2
        // (07/08) — sem CanalContext ativo o hook de BelongsToCanal não
        // teria de onde preencher canal_id (coluna NOT NULL). Também limita
        // a leitura de CommunityPost ao canal certo, mesmo padrão de
        // TestCase::seedDefaultCanalForTests()/CommunitySeeder.
        $canal = Canal::query()->where('slug', config('tenancy.default_canal_slug'))->first();
        if ($canal === null) {
            $this->command?->warn('CommunityTrendingViewsSeeder: canal default não encontrado, abortando.');

            return;
        }
        app(CanalContext::class)->set($canal);

        $posts = CommunityPost::with(['community.members'])->get();

        if ($posts->isEmpty()) {
            $this->command?->warn('CommunityTrendingViewsSeeder: nenhum community_post encontrado, rode o CommunitySeeder antes.');

            return;
        }

        // Dias no passado usados pra espalhar os views entre os buckets do
        // score (24h/7d/30d/mais antigo) — ver CommunityTrendingService.
        $daysAgoPool = [0, 1, 3, 10, 25];

        foreach ($posts as $index => $post) {
            $activeMemberIds = $post->community->members
                ->where('status', 'active')
                ->pluck('user_id')
                ->values();

            if ($activeMemberIds->isEmpty()) {
                continue;
            }

            // Posts mais recentes (índice menor dentro da comunidade) recebem
            // mais dias de view, pra ranking de tendência ter variação real
            // em vez de todo post empatado.
            $viewDays = array_slice($daysAgoPool, 0, max(1, 5 - $index % 5));

            foreach ($viewDays as $daysAgo) {
                foreach ($activeMemberIds as $userId) {
                    $date = now()->subDays($daysAgo);

                    CommunityPostView::create([
                        'community_post_id' => $post->id,
                        'user_id' => $userId,
                        'view_date' => $date->toDateString(),
                        'viewed_at' => $date,
                    ]);
                }
            }
        }
    }
}
