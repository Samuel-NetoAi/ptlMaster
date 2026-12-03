<?php

namespace Tests\Feature\Api\Canal;

use App\Models\Canal;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CanalShowTest extends TestCase
{
    use RefreshDatabase;

    public function test_tv_sim_inicia_migrada_para_tema_versionado_publicado(): void
    {
        $this->getJson('/api/canais/tv-sim-brasil')
            ->assertOk()
            ->assertJsonPath('data.theme.version', 1)
            ->assertJsonPath('data.theme.layout.template', 'tv-sim-brasil')
            ->assertJsonPath('data.theme.layout.home_order.0', 'hero')
            ->assertJsonPath('data.theme.tokens.primary', '#17C984');
    }

    public function test_busca_por_uuid(): void
    {
        $canal = Canal::factory()->create(['slug' => 'por-uuid']);

        $response = $this->getJson("/api/canais/{$canal->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.slug', 'por-uuid')
            ->assertJsonStructure([
                'data' => ['id', 'slug', 'name', 'logo_url', 'header_logo_url', 'color', 'tagline'],
            ]);
    }

    public function test_busca_por_slug(): void
    {
        Canal::factory()->create(['slug' => 'tv-sim-brasil-teste']);

        $response = $this->getJson('/api/canais/tv-sim-brasil-teste');

        $response->assertStatus(200)
            ->assertJsonPath('data.slug', 'tv-sim-brasil-teste');
    }

    public function test_canal_inexistente_retorna_404_padronizado(): void
    {
        $response = $this->getJson('/api/canais/nao-existe');

        $response->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_canal_inativo_retorna_404(): void
    {
        $canal = Canal::factory()->inactive()->create(['slug' => 'inativo']);

        $response = $this->getJson("/api/canais/{$canal->slug}");

        $response->assertStatus(404);
    }

    public function test_canal_privado_retorna_404_no_endpoint_publico(): void
    {
        $canal = Canal::factory()->private()->create(['slug' => 'privado']);

        $response = $this->getJson("/api/canais/{$canal->slug}");

        $response->assertStatus(404);
    }

    public function test_tem_throttle_ativo(): void
    {
        $canal = Canal::factory()->create(['slug' => 'com-throttle']);

        $response = $this->getJson("/api/canais/{$canal->slug}");

        $response->assertHeader('X-RateLimit-Limit');
    }
}
