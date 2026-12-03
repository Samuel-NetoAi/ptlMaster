<?php

namespace Tests\Feature\Api\Resolve;

use App\Models\Canal;
use App\Models\Content;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Resolver de deep link (item 4) — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Deep link.
 */
class ResolveContentTest extends TestCase
{
    use RefreshDatabase;

    public function test_resolve_short_publicado_devolve_type_e_canal(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-resolve',
            'is_published' => true,
            'canal_id' => $this->defaultCanal->id,
        ]);

        $response = $this->getJson("/api/resolve/content/{$short->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'short')
            ->assertJsonPath('data.canal.slug', $this->defaultCanal->slug)
            ->assertJsonPath('data.canal.id', $this->defaultCanal->uuid)
            ->assertJsonPath('data.canal.name', $this->defaultCanal->name)
            ->assertJsonPath('data.canal.logo_url', $this->defaultCanal->logo_url);
    }

    public function test_resolve_filme_devolve_type_movie(): void
    {
        $movie = Content::factory()->movie()->create(['canal_id' => $this->defaultCanal->id]);

        $this->getJson("/api/resolve/content/{$movie->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.type', 'movie');
    }

    public function test_resolve_conteudo_nao_publicado_retorna_404(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'is_published' => false,
            'canal_id' => $this->defaultCanal->id,
        ]);

        $this->getJson("/api/resolve/content/{$short->uuid}")
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_resolve_uuid_inexistente_retorna_404(): void
    {
        $this->getJson('/api/resolve/content/00000000-0000-0000-0000-000000000000')
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_resolve_conteudo_de_canal_inativo_retorna_404(): void
    {
        $canalInativo = Canal::factory()->inactive()->create(['slug' => 'inativo-resolve']);
        $content = Content::factory()->create(['canal_id' => $canalInativo->id]);

        $this->getJson("/api/resolve/content/{$content->uuid}")
            ->assertStatus(404);
    }

    public function test_resolve_conteudo_de_canal_privado_retorna_404(): void
    {
        // v1 não tem canal privado de verdade ainda, mas o filtro já vem
        // certo por padrão (fail-safe — auditoria #13).
        $canalPrivado = Canal::factory()->private()->create(['slug' => 'privado-resolve']);
        $content = Content::factory()->create(['canal_id' => $canalPrivado->id]);

        $this->getJson("/api/resolve/content/{$content->uuid}")
            ->assertStatus(404);
    }

    public function test_resolve_nao_exige_autenticacao_nem_header_x_canal(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'canal_id' => $this->defaultCanal->id,
        ]);

        // Sem actingAs, sem X-Canal — rota pública de verdade.
        $this->getJson("/api/resolve/content/{$short->uuid}", ['X-Canal' => ''])
            ->assertStatus(200);
    }

    public function test_resolve_tem_throttle_ativo(): void
    {
        $short = Content::factory()->create(['canal_id' => $this->defaultCanal->id]);

        $response = $this->getJson("/api/resolve/content/{$short->uuid}");

        $response->assertHeader('X-RateLimit-Limit');
    }
}
