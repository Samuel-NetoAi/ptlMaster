<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * GET /admin/canais — alimenta o seletor de canal do admin-apptvsim na
 * criação de conteúdo/short (ver .specs/canais-multi-tenant-painel-inicial.md,
 * §Admin restrito por canal). Diferente do GET /canais público: aqui não
 * filtra is_active/visibility, e o escopo é por admin_canal, não por role.
 */
class AdminCanalIndexTest extends TestCase
{
    use RefreshDatabase;

    private Canal $canalB;

    protected function setUp(): void
    {
        parent::setUp();
        $this->canalB = Canal::factory()->create(['slug' => 'canal-b']);
    }

    public function test_super_admin_ve_todos_os_canais_incluindo_inativo(): void
    {
        $super = User::factory()->admin()->create();
        $inativo = Canal::factory()->inactive()->create(['slug' => 'inativo']);

        $response = $this->actingAs($super)->getJson('/api/admin/canais');

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertContains($this->defaultCanal->slug, $slugs->all());
        $this->assertContains('canal-b', $slugs->all());
        $this->assertContains($inativo->slug, $slugs->all());
    }

    public function test_editor_ve_apenas_os_canais_vinculados(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $response = $this->actingAs($editor)->getJson('/api/admin/canais');

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertContains($this->defaultCanal->slug, $slugs->all());
        $this->assertNotContains('canal-b', $slugs->all());
    }

    public function test_editor_sem_canal_vinculado_recebe_lista_vazia(): void
    {
        $editor = User::factory()->editor()->create();

        $response = $this->actingAs($editor)->getJson('/api/admin/canais');

        $response->assertOk()->assertJsonPath('data', []);
    }

    public function test_resposta_inclui_is_active(): void
    {
        $super = User::factory()->admin()->create();

        $response = $this->actingAs($super)->getJson('/api/admin/canais');

        $item = collect($response->json('data'))->firstWhere('slug', $this->defaultCanal->slug);
        $this->assertArrayHasKey('is_active', $item);
        $this->assertTrue($item['is_active']);
    }

    public function test_nao_autenticado_recebe_401(): void
    {
        $this->getJson('/api/admin/canais')->assertStatus(401);
    }
}
