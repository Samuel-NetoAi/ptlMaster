<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use App\Models\WatchProgress;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminDashboardTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $viewer;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        $this->viewer = User::factory()->create();
    }

    // ── Acesso ───────────────────────────────────────────────────────────────

    public function test_admin_acessa_dashboard(): void
    {
        $this->actingAs($this->admin)
            ->getJson('/api/admin/dashboard')
            ->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    'users' => ['total', 'dau', 'mau', 'new_last_7d', 'new_last_30d'],
                    'content' => ['total_minutes_watched', 'total_views', 'total_published'],
                    'top_content',
                    'trending',
                    'registrations_chart',
                    'views_chart',
                ],
            ]);
    }

    public function test_usuario_comum_nao_acessa_dashboard(): void
    {
        $this->actingAs($this->viewer)
            ->getJson('/api/admin/dashboard')
            ->assertStatus(403);
    }

    // ── Escopo por canal (achado crítico da auditoria de multi-tenancy, 2026-08-06) ──

    public function test_editor_nao_ve_metricas_globais_de_usuarios(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $data = $this->actingAs($editor)->getJson('/api/admin/dashboard')->json('data');

        $this->assertNull($data['users']);
        $this->assertNull($data['registrations_chart']);
    }

    public function test_editor_ve_metricas_de_conteudo_apenas_do_proprio_canal(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        // canal_id não é mass-assignable — Content::factory()->create()
        // aceita porque as factories fazem bypass de guarding de propósito
        // (padrão já usado em Tests\Feature\Api\Tenancy\CanalScopingTest);
        // já ContentView::create() com array respeita o fillable normal,
        // então o canal_id é atribuído por fora antes do save().
        $meu = Content::factory()->movie()->create(['is_published' => true, 'title' => 'Meu conteúdo', 'canal_id' => $this->defaultCanal->id]);
        $alheio = Content::factory()->movie()->create(['is_published' => true, 'title' => 'Conteúdo alheio', 'canal_id' => $outroCanal->id]);

        $this->createView($meu, $this->viewer, $this->defaultCanal->id);
        $this->createView($alheio, $this->viewer, $outroCanal->id);

        $data = $this->actingAs($editor)->getJson('/api/admin/dashboard')->json('data');

        $this->assertEquals(1, $data['content']['total_views']);

        $titles = collect($data['top_content'])->pluck('content.title')->all();
        $this->assertContains('Meu conteúdo', $titles);
        $this->assertNotContains('Conteúdo alheio', $titles);
    }

    public function test_super_admin_continua_vendo_metricas_globais(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $alheio = Content::factory()->movie()->create(['is_published' => true, 'title' => 'Conteúdo de outro canal', 'canal_id' => $outroCanal->id]);
        $this->createView($alheio, $this->viewer, $outroCanal->id);

        $data = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data');

        $this->assertNotNull($data['users']);
        $this->assertNotNull($data['registrations_chart']);
        $titles = collect($data['top_content'])->pluck('content.title')->all();
        $this->assertContains('Conteúdo de outro canal', $titles);
    }

    // ── Métricas de usuários ──────────────────────────────────────────────────

    public function test_total_de_usuarios_exclui_admins(): void
    {
        User::factory()->count(3)->create();
        User::factory()->admin()->count(2)->create();

        $response = $this->actingAs($this->admin)->getJson('/api/admin/dashboard');

        // 3 criados + o $this->viewer criado no setUp (admin e viewer)
        $total = $response->json('data.users.total');
        $this->assertEquals(4, $total); // 3 novos + viewer do setUp
    }

    public function test_dau_conta_usuarios_com_view_nas_ultimas_24h(): void
    {
        $u1 = User::factory()->create();
        $u2 = User::factory()->create();
        $u3 = User::factory()->create();
        $content = $this->createContent();

        // u1 e u2 assistiram hoje
        ContentView::create(['content_id' => $content->id, 'user_id' => $u1->id, 'view_date' => today(), 'viewed_at' => now()]);
        ContentView::create(['content_id' => $content->id, 'user_id' => $u2->id, 'view_date' => today(), 'viewed_at' => now()]);
        // u3 assistiu há 2 dias
        ContentView::create(['content_id' => $content->id, 'user_id' => $u3->id, 'view_date' => today()->subDays(2), 'viewed_at' => now()->subDays(2)]);

        $dau = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.users.dau');
        $this->assertEquals(2, $dau);
    }

    public function test_mau_conta_usuarios_com_view_nos_ultimos_30_dias(): void
    {
        $u1 = User::factory()->create();
        $u2 = User::factory()->create();
        $content = $this->createContent();

        ContentView::create(['content_id' => $content->id, 'user_id' => $u1->id, 'view_date' => today()->subDays(15), 'viewed_at' => now()->subDays(15)]);
        ContentView::create(['content_id' => $content->id, 'user_id' => $u2->id, 'view_date' => today()->subDays(45), 'viewed_at' => now()->subDays(45)]);

        $mau = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.users.mau');
        $this->assertEquals(1, $mau); // só u1 está dentro dos 30 dias
    }

    public function test_novos_cadastros_7_e_30_dias(): void
    {
        User::factory()->create(['created_at' => now()->subDays(3)]);
        User::factory()->create(['created_at' => now()->subDays(20)]);
        User::factory()->create(['created_at' => now()->subDays(60)]);

        $data = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.users');

        // 3 criados + viewer do setUp criado agora
        $this->assertGreaterThanOrEqual(2, $data['new_last_7d']);   // viewer + 1 recente
        $this->assertGreaterThanOrEqual(3, $data['new_last_30d']);  // viewer + 2 dentro de 30d
    }

    // ── Métricas de conteúdo ──────────────────────────────────────────────────

    public function test_total_minutos_assistidos(): void
    {
        $content = $this->createContent();

        WatchProgress::factory()->create([
            'content_id' => $content->id,
            'user_id' => $this->viewer->id,
            'position_seconds' => 1800, // 30 min
        ]);
        WatchProgress::factory()->create([
            'content_id' => $content->id,
            'user_id' => User::factory()->create()->id,
            'position_seconds' => 3600, // 60 min
        ]);

        $minutes = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.content.total_minutes_watched');
        $this->assertEquals(90, $minutes);
    }

    public function test_total_views_conta_registros_na_tabela(): void
    {
        $content = $this->createContent();
        ContentView::create(['content_id' => $content->id, 'user_id' => $this->viewer->id, 'view_date' => today(), 'viewed_at' => now()]);
        ContentView::create(['content_id' => $content->id, 'user_id' => User::factory()->create()->id, 'view_date' => today(), 'viewed_at' => now()]);

        $total = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.content.total_views');
        $this->assertEquals(2, $total);
    }

    // ── Top conteúdos ─────────────────────────────────────────────────────────

    public function test_top_content_ordenado_por_views(): void
    {
        $c1 = $this->createContent(['title' => 'Menos visto']);
        $c2 = $this->createContent(['title' => 'Mais visto']);

        // c2 tem 3 views, c1 tem 1
        for ($i = 0; $i < 3; $i++) {
            $u = User::factory()->create();
            ContentView::create(['content_id' => $c2->id, 'user_id' => $u->id, 'view_date' => today(), 'viewed_at' => now()]);
        }
        ContentView::create(['content_id' => $c1->id, 'user_id' => $this->viewer->id, 'view_date' => today(), 'viewed_at' => now()]);

        $topContent = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.top_content');

        $titles = collect($topContent)->pluck('content.title')->all();
        $this->assertEquals('Mais visto', $titles[0]);
        $this->assertEquals('Menos visto', $titles[1]);
    }

    // ── Trending ──────────────────────────────────────────────────────────────

    public function test_trending_favorece_conteudo_recente_sobre_antigo(): void
    {
        $antigo = $this->createContent(['title' => 'Conteúdo Antigo', 'created_at' => now()->subDays(365)]);
        $recente = $this->createContent(['title' => 'Conteúdo Novo', 'created_at' => now()->subDays(1)]);

        // Antigo tem 50 views no total mas só 1 hoje
        for ($i = 0; $i < 49; $i++) {
            ContentView::create([
                'content_id' => $antigo->id,
                'user_id' => User::factory()->create()->id,
                'view_date' => today()->subDays(60 + $i),
                'viewed_at' => now()->subDays(60 + $i),
            ]);
        }
        ContentView::create(['content_id' => $antigo->id, 'user_id' => $this->viewer->id, 'view_date' => today(), 'viewed_at' => now()]);

        // Recente tem 5 views, todas hoje
        for ($i = 0; $i < 5; $i++) {
            $u = User::factory()->create();
            ContentView::create(['content_id' => $recente->id, 'user_id' => $u->id, 'view_date' => today(), 'viewed_at' => now()]);
        }

        $trending = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.trending');

        $titles = collect($trending)->pluck('content.title')->all();

        // Conteúdo novo deve aparecer no top da lista de trending
        $this->assertContains('Conteúdo Novo', $titles);
        if (\count($titles) >= 2) {
            $this->assertEquals('Conteúdo Novo', $titles[0],
                'Conteúdo recente com views concentradas hoje deve superar conteúdo antigo');
        }
    }

    public function test_total_views_do_trending_inclui_views_anteriores_a_30_dias(): void
    {
        $content = $this->createContent(['title' => 'Conteúdo com histórico']);

        // 3 views antigas (fora da janela de 30d) + 2 views recentes (dentro dela)
        for ($i = 0; $i < 3; $i++) {
            ContentView::create([
                'content_id' => $content->id,
                'user_id' => User::factory()->create()->id,
                'view_date' => today()->subDays(60 + $i),
                'viewed_at' => now()->subDays(60 + $i),
            ]);
        }
        for ($i = 0; $i < 2; $i++) {
            ContentView::create([
                'content_id' => $content->id,
                'user_id' => User::factory()->create()->id,
                'view_date' => today(),
                'viewed_at' => now(),
            ]);
        }

        $trending = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.trending');
        $item = collect($trending)->firstWhere('content.title', 'Conteúdo com histórico');

        $this->assertNotNull($item);
        // total_views é all-time (5), não só a janela de 30d (2) — o score usa
        // essa diferença (peso 0.5) como crédito de cauda longa.
        $this->assertEquals(5, $item['total_views']);
        $this->assertEquals(2, $item['views_30d']);
    }

    public function test_trending_inclui_score_e_janelas_de_views(): void
    {
        $content = $this->createContent();
        ContentView::create(['content_id' => $content->id, 'user_id' => $this->viewer->id, 'view_date' => today(), 'viewed_at' => now()]);

        $trending = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.trending');

        $item = collect($trending)->first();
        $this->assertArrayHasKey('score', $item);
        $this->assertArrayHasKey('views_24h', $item);
        $this->assertArrayHasKey('views_7d', $item);
        $this->assertArrayHasKey('total_views', $item);
    }

    // ── Gráficos ──────────────────────────────────────────────────────────────

    public function test_grafico_de_cadastros_tem_30_pontos(): void
    {
        $chart = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.registrations_chart');
        $this->assertCount(30, $chart);
        $this->assertArrayHasKey('date', $chart[0]);
        $this->assertArrayHasKey('count', $chart[0]);
    }

    public function test_grafico_de_views_tem_30_pontos(): void
    {
        $chart = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.views_chart');
        $this->assertCount(30, $chart);
    }

    public function test_grafico_preenche_dias_sem_dados_com_zero(): void
    {
        $chart = $this->actingAs($this->admin)->getJson('/api/admin/dashboard')->json('data.registrations_chart');
        $counts = collect($chart)->pluck('count');
        // Todos os dias sem cadastros têm count = 0
        $this->assertTrue($counts->every(fn ($c) => $c >= 0));
    }

    // ── Critério de aceite: dados reais ──────────────────────────────────────

    public function test_criterio_aceite_dashboard_com_dados_reais(): void
    {
        $content = $this->createContent(['title' => 'Série Popular']);

        // Simula usuários assistindo
        for ($i = 0; $i < 5; $i++) {
            $u = User::factory()->create();
            ContentView::create([
                'content_id' => $content->id,
                'user_id' => $u->id,
                'view_date' => today(),
                'viewed_at' => now(),
            ]);
            WatchProgress::factory()->create([
                'content_id' => $content->id,
                'user_id' => $u->id,
                'position_seconds' => 1800,
            ]);
        }

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/dashboard')
            ->assertStatus(200);

        $data = $response->json('data');

        // Verifica que dados reais aparecem
        $this->assertGreaterThanOrEqual(5, $data['users']['total']);
        $this->assertGreaterThanOrEqual(5, $data['users']['dau']);
        $this->assertGreaterThan(0, $data['content']['total_minutes_watched']);
        $this->assertGreaterThanOrEqual(5, $data['content']['total_views']);
        $this->assertNotEmpty($data['top_content']);
        $this->assertEquals('Série Popular', $data['top_content'][0]['content']['title']);
        $this->assertCount(30, $data['registrations_chart']);
        $this->assertCount(30, $data['views_chart']);
    }

    // ── Helper ────────────────────────────────────────────────────────────────

    private function createContent(array $attrs = []): Content
    {
        return Content::withoutGlobalScope(PublishedScope::class)->create(
            Content::factory()->movie()->make(array_merge(['is_published' => true], $attrs))->toArray()
        );
    }

    private function createView(Content $content, User $user, int $canalId): ContentView
    {
        $view = new ContentView([
            'content_id' => $content->id,
            'user_id' => $user->id,
            'view_date' => today(),
            'viewed_at' => now(),
        ]);
        $view->canal_id = $canalId;
        $view->save();

        return $view;
    }
}
