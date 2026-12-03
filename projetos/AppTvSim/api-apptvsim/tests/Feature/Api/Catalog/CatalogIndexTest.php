<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\ContentView;
use App\Models\User;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CatalogIndexTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_retorna_carrosseis_de_categorias_ativas(): void
    {
        $category = Category::factory()->create(['display_order' => 1]);
        $contents = Content::factory()->movie()->count(3)->create();
        $category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id, $i) => [$id => ['display_order' => ($i + 1) * 10]])->all()
        );

        $response = $this->actingAs($this->user)->getJson('/api/catalog');

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    '*' => ['category' => ['id', 'name', 'slug'], 'items', 'total', 'has_more'],
                ],
            ]);
    }

    public function test_categorias_inativas_nao_aparecem(): void
    {
        Category::factory()->inactive()->create(['slug' => 'inativa']);
        $active = Category::factory()->create(['slug' => 'ativa']);

        $response = $this->actingAs($this->user)->getJson('/api/catalog');

        $slugs = collect($response->json('data'))->pluck('category.slug');
        $this->assertContains('ativa', $slugs->all());
        $this->assertNotContains('inativa', $slugs->all());
    }

    public function test_ordenacao_por_display_order(): void
    {
        Category::factory()->create(['display_order' => 5, 'slug' => 'segunda']);
        Category::factory()->create(['display_order' => 1, 'slug' => 'primeira']);

        $response = $this->actingAs($this->user)->getJson('/api/catalog');

        $slugs = collect($response->json('data'))->pluck('category.slug')->all();
        $this->assertEquals('primeira', $slugs[0]);
        $this->assertEquals('segunda', $slugs[1]);
    }

    public function test_limit_customizado_e_respeitado(): void
    {
        $category = Category::factory()->create();
        $contents = Content::factory()->movie()->count(10)->create();
        $category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id, $i) => [$id => ['display_order' => ($i + 1) * 10]])->all()
        );

        $response = $this->actingAs($this->user)->getJson('/api/catalog?limit=3');

        $items = collect($response->json('data'))->first()['items'];
        $this->assertCount(3, $items);
    }

    public function test_has_more_true_quando_categoria_tem_mais_itens_que_o_limit(): void
    {
        $category = Category::factory()->create();
        $contents = Content::factory()->movie()->count(25)->create();
        $category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id, $i) => [$id => ['display_order' => ($i + 1) * 10]])->all()
        );

        $response = $this->actingAs($this->user)->getJson('/api/catalog?limit=20');

        $carousel = collect($response->json('data'))->first();
        $this->assertTrue($carousel['has_more']);
        $this->assertEquals(25, $carousel['total']);
    }

    public function test_has_more_false_quando_categoria_cabe_no_limit(): void
    {
        $category = Category::factory()->create();
        $contents = Content::factory()->movie()->count(5)->create();
        $category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id, $i) => [$id => ['display_order' => ($i + 1) * 10]])->all()
        );

        $response = $this->actingAs($this->user)->getJson('/api/catalog?limit=20');

        $carousel = collect($response->json('data'))->first();
        $this->assertFalse($carousel['has_more']);
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->getJson('/api/catalog')
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_catalog_com_type_retorna_lista_plana_para_home(): void
    {
        Content::factory()->movie()->count(3)->movie()->create();
        Content::factory()->movie()->count(2)->series()->create();

        $response = $this->actingAs($this->user)->getJson('/api/catalog?type=movie&sort=popularity');

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    '*' => ['id', 'title', 'type', 'thumbnail_url', 'release_year', 'duration_minutes', 'rating', 'is_premium', 'genres'],
                ],
            ]);

        $types = collect($response->json('data'))->pluck('type')->unique()->all();
        $this->assertEquals(['movie'], $types);
    }

    public function test_trending_e_new_releases_retorna_listas_planas(): void
    {
        Content::factory()->movie()->count(4)->create();

        $trending = $this->actingAs($this->user)->getJson('/api/catalog/trending');
        $releases = $this->actingAs($this->user)->getJson('/api/catalog/new-releases');

        $trending->assertStatus(200)
            ->assertJsonStructure(['data' => [['id', 'title', 'type']]]);
        $releases->assertStatus(200)
            ->assertJsonStructure(['data' => [['id', 'title', 'type']]]);
    }

    public function test_new_releases_com_days_traz_so_publicados_no_periodo(): void
    {
        $recente = Content::factory()->series()->create(['title' => 'Recente']);
        $recente->forceFill(['published_at' => now()->subDays(3)])->save();
        $maisRecente = Content::factory()->series()->create(['title' => 'Mais recente']);
        $maisRecente->forceFill(['published_at' => now()->subDay()])->save();
        $antigo = Content::factory()->series()->create(['title' => 'Antigo']);
        $antigo->forceFill(['published_at' => now()->subDays(45)])->save();

        $response = $this->actingAs($this->user)
            ->getJson('/api/catalog/new-releases?days=30');

        $response->assertStatus(200);
        $this->assertSame(
            [$maisRecente->uuid, $recente->uuid],
            collect($response->json('data'))->pluck('id')->all(),
        );
        $this->assertNotNull($response->json('data.0.published_at'));
    }

    public function test_published_at_marca_a_primeira_publicacao(): void
    {
        $content = Content::factory()->series()->create(['is_published' => false]);
        $this->assertNull($content->published_at);

        $content->update(['is_published' => true]);
        $primeira = $content->fresh()->published_at;
        $this->assertNotNull($primeira);

        $this->travel(2)->days();
        $content->update(['is_published' => false]);
        $content->update(['is_published' => true]);
        $this->assertTrue($primeira->equalTo(
            Content::withoutGlobalScopes()->find($content->id)->published_at,
        ));
    }

    public function test_trending_nao_inclui_shorts(): void
    {
        Content::factory()->movie()->count(2)->movie()->create();
        Content::factory()->create(['type' => 'short', 'title' => 'Short vazado']);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/trending');

        $types = collect($response->json('data'))->pluck('type')->unique()->all();
        $this->assertNotContains('short', $types);
    }

    public function test_new_releases_nao_inclui_shorts(): void
    {
        Content::factory()->movie()->count(2)->series()->create();
        Content::factory()->create(['type' => 'short', 'title' => 'Short vazado']);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/new-releases');

        $types = collect($response->json('data'))->pluck('type')->unique()->all();
        $this->assertNotContains('short', $types);
    }

    public function test_trending_prioriza_engajamento_e_completa_com_catalogo(): void
    {
        // Mais antigo, mas muito assistido — se o endpoint ainda ordenasse
        // por release_year (comportamento antigo), perderia a primeira posição
        // pro conteúdo sem nenhuma view abaixo.
        $popular = Content::factory()->movie()->create(['release_year' => 2015]);
        $semViews = Content::factory()->movie()->create(['release_year' => 2026]);

        $this->registerViews($popular, 5);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/trending');

        $response->assertStatus(200);
        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertSame($popular->uuid, $ids[0]);
        $this->assertContains($semViews->uuid, $ids);
    }

    public function test_trending_preenche_ate_dez_sem_repetir_conteudos(): void
    {
        $contents = Content::factory()->movie()->count(12)->movie()->create();
        $this->registerViews($contents->first(), 3);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/trending');

        $response->assertStatus(200)->assertJsonCount(10, 'data');

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertCount(10, $ids->unique());
    }

    public function test_trending_intercala_os_tipos_disponiveis(): void
    {
        $movies = Content::factory()->movie()->count(4)->movie()->create();
        Content::factory()->movie()->count(4)->series()->create();
        Content::factory()->movie()->count(4)->create(['type' => 'doc']);

        foreach ($movies as $movie) {
            $this->registerViews($movie, 2);
        }

        $response = $this->actingAs($this->user)->getJson('/api/catalog/trending');

        $response->assertStatus(200)->assertJsonCount(10, 'data');

        $types = collect($response->json('data'))->pluck('type');
        $this->assertEqualsCanonicalizing(['movie', 'series', 'doc'], $types->unique()->all());

        $types->sliding(2)->each(function ($pair) {
            $this->assertNotSame($pair->first(), $pair->last());
        });
    }

    public function test_trending_nao_vaza_engajamento_de_outro_canal(): void
    {
        $context = app(CanalContext::class);

        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal-trending']);
        $context->set($outroCanal);
        $conteudoDeOutroCanal = Content::factory()->movie()->create();
        $this->registerViews($conteudoDeOutroCanal, 5);

        // Restaura o contexto pro canal padrão antes de chamar o endpoint —
        // o X-Canal injetado pelo TestCase aponta pro defaultCanal.
        $context->set($this->defaultCanal);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/trending');

        $response->assertStatus(200);
        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertNotContains($conteudoDeOutroCanal->uuid, $ids);
    }

    private function registerViews(Content $content, int $count): void
    {
        User::factory()->count($count)->create()->each(
            fn (User $viewer) => ContentView::create([
                'content_id' => $content->id,
                'user_id' => $viewer->id,
                'view_date' => now()->toDateString(),
                'viewed_at' => now(),
            ])
        );
    }
}
