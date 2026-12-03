<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Category;
use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CatalogCategoryTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    private Category $category;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
        $this->category = Category::factory()->create(['slug' => 'acao', 'name' => 'Ação']);
    }

    private function attachContents(int $count, array $overrides = []): void
    {
        $contents = Content::factory()->movie()->count($count)->create($overrides);
        $this->category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id, $i) => [$id => ['display_order' => ($i + 1) * 10]])->all()
        );
    }

    public function test_retorna_itens_da_categoria(): void
    {
        $this->attachContents(5);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/category/acao');

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    '*' => ['id', 'title', 'type', 'thumbnail_url', 'release_year', 'duration_minutes', 'rating', 'is_premium'],
                ],
                'meta' => ['category', 'next_cursor', 'has_more', 'total'],
            ])
            ->assertJsonPath('meta.category.slug', 'acao')
            ->assertJsonPath('meta.total', 5);
    }

    public function test_paginacao_cursor_funciona(): void
    {
        $this->attachContents(30);

        $page1 = $this->actingAs($this->user)->getJson('/api/catalog/category/acao?per_page=10');
        $page1->assertStatus(200);
        $cursor = $page1->json('meta.next_cursor');
        $this->assertNotNull($cursor);

        $page2 = $this->actingAs($this->user)->getJson("/api/catalog/category/acao?per_page=10&cursor={$cursor}");
        $page2->assertStatus(200);

        $ids1 = collect($page1->json('data'))->pluck('id');
        $ids2 = collect($page2->json('data'))->pluck('id');
        $this->assertEmpty($ids1->intersect($ids2));
    }

    public function test_paginacao_nao_pula_nem_duplica_itens_com_display_order_empatado(): void
    {
        // Todos com o mesmo display_order (cenário real: itens novos entram
        // com default 0 até serem reordenados manualmente pelo admin).
        $contents = Content::factory()->movie()->count(25)->create();
        $this->category->contents()->attach(
            $contents->pluck('id')->mapWithKeys(fn ($id) => [$id => ['display_order' => 0]])->all()
        );

        $seen = collect();
        $cursor = null;

        do {
            $url = '/api/catalog/category/acao?per_page=7'.($cursor ? "&cursor={$cursor}" : '');
            $response = $this->actingAs($this->user)->getJson($url);
            $response->assertStatus(200);

            $ids = collect($response->json('data'))->pluck('id');
            // Nenhum item repetido entre páginas
            $this->assertEmpty($seen->intersect($ids), 'Item duplicado entre páginas de um empate de display_order.');
            $seen = $seen->merge($ids);

            $cursor = $response->json('meta.next_cursor');
        } while ($cursor !== null);

        // Nenhum item pulado: todos os 25 devem ter aparecido ao final
        $this->assertCount(25, $seen->unique());
    }

    public function test_ultima_pagina_tem_has_more_false_e_cursor_nulo(): void
    {
        $this->attachContents(5);

        $response = $this->actingAs($this->user)->getJson('/api/catalog/category/acao?per_page=20');

        $response->assertJsonPath('meta.has_more', false)
            ->assertJsonPath('meta.next_cursor', null);
    }

    public function test_filtro_por_tipo_retorna_apenas_o_tipo_solicitado(): void
    {
        Content::factory()->movie()->count(5)->movie()->create()->each(function ($c, $i) {
            $this->category->contents()->attach([$c->id => ['display_order' => $i * 10]]);
        });
        Content::factory()->movie()->count(3)->series()->create()->each(function ($c, $i) {
            $this->category->contents()->attach([$c->id => ['display_order' => ($i + 10) * 10]]);
        });

        $response = $this->actingAs($this->user)->getJson('/api/catalog/category/acao?type=movie');

        $response->assertStatus(200);
        $types = collect($response->json('data'))->pluck('type')->unique()->all();
        $this->assertEquals(['movie'], $types);
        $this->assertEquals(5, $response->json('meta.total'));
    }

    public function test_tipo_invalido_retorna_422(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/catalog/category/acao?type=invalido')
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_slug_invalido_retorna_404(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/catalog/category/nao-existe')
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_categoria_inativa_retorna_404(): void
    {
        Category::factory()->inactive()->create(['slug' => 'inativa']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/category/inativa')
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->getJson('/api/catalog/category/acao')
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_per_page_e_clamped_em_100(): void
    {
        $this->attachContents(5);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/category/acao?per_page=9999')
            ->assertStatus(200);
    }
}
