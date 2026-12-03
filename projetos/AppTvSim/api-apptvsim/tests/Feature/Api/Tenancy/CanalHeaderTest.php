<?php

namespace Tests\Feature\Api\Tenancy;

use App\Models\Canal;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Validação do header `X-Canal` no grupo escopado — ver ResolveCanal e
 * .specs/canais-multi-tenant-painel-inicial.md, §Backend — rotas e contrato.
 */
class CanalHeaderTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_header_ausente_retorna_400_canal_required(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => ''])
            ->assertStatus(400)
            ->assertJsonPath('error.code', 'CANAL_REQUIRED');
    }

    public function test_header_com_slug_inexistente_retorna_404_canal_not_found(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => 'nao-existe'])
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'CANAL_NOT_FOUND');
    }

    public function test_header_de_canal_inativo_retorna_404(): void
    {
        $inativo = Canal::factory()->inactive()->create(['slug' => 'inativo']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => $inativo->slug])
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'CANAL_NOT_FOUND');
    }

    public function test_header_de_canal_privado_retorna_404_no_v1(): void
    {
        // v1 só tem canal público — ResolveCanal filtra visibility=public
        // explicitamente (fail-safe pra quando canal privado existir de
        // verdade, antes do mecanismo de membership — ver §Canais privados).
        $privado = Canal::factory()->private()->create(['slug' => 'privado']);

        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => $privado->slug])
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'CANAL_NOT_FOUND');
    }

    public function test_header_com_charset_invalido_retorna_404_nao_500(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => 'algo com espaço/barra'])
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'CANAL_NOT_FOUND');
    }

    public function test_header_aceita_uuid_ou_slug(): void
    {
        $canal = $this->defaultCanal;

        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => $canal->uuid])
            ->assertStatus(200);

        $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => $canal->slug])
            ->assertStatus(200);
    }

    public function test_sem_token_retorna_401_antes_de_checar_canal(): void
    {
        // auth:sanctum vem antes de resolve.canal no grupo — 401 acontece
        // independente do header de canal estar certo, errado ou ausente.
        $this->getJson('/api/catalog', ['X-Canal' => ''])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_rotas_nao_escopadas_nao_exigem_x_canal(): void
    {
        // user/profile não tem canal_id (conta é global) — não deve exigir
        // o header, mesmo estando atrás do mesmo auth:sanctum.
        $this->actingAs($this->user)
            ->getJson('/api/user/profile', ['X-Canal' => ''])
            ->assertStatus(200);
    }
}
