<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CatalogSearchTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_busca_por_titulo_retorna_resultados(): void
    {
        Content::factory()->create(['title' => 'Jerusa Defende']);
        Content::factory()->create(['title' => 'Arquivo Delta']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/search?q=jerusa')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.title', 'Jerusa Defende');
    }

    public function test_busca_case_insensitive(): void
    {
        Content::factory()->create(['title' => 'Horizonte em Chamas']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/search?q=HORIZONTE')
            ->assertOk()
            ->assertJsonCount(1, 'data');
    }

    public function test_busca_vazia_retorna_lista_vazia(): void
    {
        Content::factory()->count(3)->create();

        $this->actingAs($this->user)
            ->getJson('/api/catalog/search?q=')
            ->assertOk()
            ->assertJsonCount(0, 'data')
            ->assertJsonPath('meta.total', 0);
    }

    public function test_busca_sem_resultado_retorna_lista_vazia(): void
    {
        Content::factory()->create(['title' => 'Filme Existente']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/search?q=xyznaoexiste')
            ->assertOk()
            ->assertJsonCount(0, 'data');
    }

    public function test_busca_com_filtro_de_tipo(): void
    {
        Content::factory()->movie()->create(['title' => 'Drama do Norte']);
        Content::factory()->series()->create(['title' => 'Drama do Sul']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog/search?q=drama&type=movie')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.type', 'movie');
    }

    public function test_sem_autenticacao_retorna_401(): void
    {
        $this->getJson('/api/catalog/search?q=teste')
            ->assertStatus(401);
    }
}
