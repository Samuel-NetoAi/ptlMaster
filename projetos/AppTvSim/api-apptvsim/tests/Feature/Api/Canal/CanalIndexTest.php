<?php

namespace Tests\Feature\Api\Canal;

use App\Models\Canal;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CanalIndexTest extends TestCase
{
    use RefreshDatabase;

    public function test_lista_canais_ativos_e_publicos_sem_autenticacao(): void
    {
        Canal::factory()->create(['slug' => 'ativo-publico']);

        $response = $this->getJson('/api/canais');

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    '*' => ['id', 'slug', 'name', 'logo_url', 'header_logo_url', 'color', 'tagline', 'display_order'],
                ],
            ]);

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertContains('ativo-publico', $slugs->all());
    }

    public function test_canal_inativo_nao_aparece(): void
    {
        Canal::factory()->inactive()->create(['slug' => 'inativo']);
        Canal::factory()->create(['slug' => 'ativo']);

        $response = $this->getJson('/api/canais');

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertNotContains('inativo', $slugs->all());
        $this->assertContains('ativo', $slugs->all());
    }

    public function test_canal_privado_nao_aparece_no_grid_publico(): void
    {
        Canal::factory()->private()->create(['slug' => 'privado']);
        Canal::factory()->create(['slug' => 'publico']);

        $response = $this->getJson('/api/canais');

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertNotContains('privado', $slugs->all());
        $this->assertContains('publico', $slugs->all());
    }

    public function test_ordenacao_por_display_order(): void
    {
        // display_order bem acima do baseline (tv-sim-brasil = 1, criado
        // pela migration de backfill em toda run de RefreshDatabase) — o
        // teste importa é a ordem RELATIVA entre os dois canais que ele
        // mesmo criou, não a posição absoluta no array (que depende de
        // quantos canais de baseline existem).
        Canal::factory()->create(['slug' => 'segundo', 'display_order' => 502]);
        Canal::factory()->create(['slug' => 'primeiro', 'display_order' => 501]);

        $response = $this->getJson('/api/canais');

        $slugs = collect($response->json('data'))->pluck('slug')->all();
        $this->assertLessThan(
            array_search('segundo', $slugs, true),
            array_search('primeiro', $slugs, true),
        );
    }

    public function test_nao_vaza_campos_administrativos(): void
    {
        Canal::factory()->create(['slug' => 'canal-x']);

        $response = $this->getJson('/api/canais');

        $item = collect($response->json('data'))->firstWhere('slug', 'canal-x');
        $this->assertArrayNotHasKey('visibility', $item);
        $this->assertArrayNotHasKey('is_active', $item);
    }

    public function test_tem_throttle_ativo(): void
    {
        // Item 10 — checklist de segurança: endpoint público sem auth
        // precisa de limite por IP (anti-scraping/DoS, auditoria #6).
        $response = $this->getJson('/api/canais');

        $response->assertHeader('X-RateLimit-Limit');
    }
}
