<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Gating por papel de admin (#3 da auditoria) e por canal (item 3 do roadmap
 * de .specs/canais-multi-tenant-painel-inicial.md — admin_canal):
 * - viewer: somente leitura, qualquer canal
 * - editor: gerencia catálogo, mas só nos canais em que é admin_canal; não
 *   gerencia usuários
 * - super_admin: tudo, em qualquer canal (bypass de admin_canal)
 */
class AdminRolePermissionsTest extends TestCase
{
    use RefreshDatabase;

    private function contentPayload(?string $canalUuid = null): array
    {
        return [
            'title' => 'Conteúdo de Teste',
            'type' => 'movie',
            'release_year' => 2025,
            'canal' => $canalUuid ?? $this->defaultCanal->uuid,
        ];
    }

    // ── viewer ────────────────────────────────────────────────────────────────

    public function test_viewer_pode_ler_catalogo(): void
    {
        $viewer = User::factory()->viewer()->create();

        $this->actingAs($viewer)
            ->getJson('/api/admin/contents')
            ->assertStatus(200);
    }

    public function test_viewer_nao_pode_criar_conteudo(): void
    {
        $viewer = User::factory()->viewer()->create();

        $this->actingAs($viewer)
            ->postJson('/api/admin/contents', $this->contentPayload())
            ->assertStatus(403);
    }

    public function test_viewer_nao_pode_criar_short(): void
    {
        $viewer = User::factory()->viewer()->create();

        $this->actingAs($viewer)
            ->postJson('/api/admin/shorts', ['title' => 'Short'])
            ->assertStatus(403);
    }

    // ── editor ──────────────────────────────────────────────────────────────

    public function test_editor_pode_criar_conteudo_no_proprio_canal(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $this->actingAs($editor)
            ->postJson('/api/admin/contents', $this->contentPayload())
            ->assertStatus(201);
    }

    public function test_editor_sem_acesso_ao_canal_recebe_403(): void
    {
        // Editor com role certa, mas sem vínculo admin_canal — role sozinha
        // não basta mais; precisa ser membro do canal (auditoria #10).
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)
            ->postJson('/api/admin/contents', $this->contentPayload())
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_editor_de_um_canal_nao_escreve_em_outro(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);

        $this->actingAs($editor)
            ->postJson('/api/admin/contents', $this->contentPayload($outroCanal->uuid))
            ->assertStatus(403);
    }

    public function test_editor_nao_pode_criar_short_sem_acesso_ao_canal(): void
    {
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)
            ->postJson('/api/admin/shorts', ['title' => 'Short', 'canal' => $this->defaultCanal->uuid])
            ->assertStatus(403);
    }

    public function test_editor_nao_pode_gerenciar_usuarios(): void
    {
        $editor = User::factory()->editor()->create();
        $target = User::factory()->create();

        $this->actingAs($editor)
            ->patchJson("/api/admin/users/{$target->uuid}/ban", ['reason' => 'teste'])
            ->assertStatus(403);
    }

    // ── super_admin ───────────────────────────────────────────────────────────

    public function test_super_admin_pode_criar_conteudo(): void
    {
        $super = User::factory()->admin()->create();

        $this->actingAs($super)
            ->postJson('/api/admin/contents', $this->contentPayload())
            ->assertStatus(201);
    }

    public function test_super_admin_cria_conteudo_em_canal_sem_ser_membro(): void
    {
        // Bypass de admin_canal: super_admin nunca precisa de vínculo — é
        // exatamente o que diferencia o papel do editor.
        $super = User::factory()->admin()->create();
        $outroCanal = Canal::factory()->create(['slug' => 'canal-sem-vinculo']);

        $this->actingAs($super)
            ->postJson('/api/admin/contents', $this->contentPayload($outroCanal->uuid))
            ->assertStatus(201);
    }

    public function test_super_admin_pode_gerenciar_usuarios(): void
    {
        $super = User::factory()->admin()->create();
        $target = User::factory()->create();

        $this->actingAs($super)
            ->patchJson("/api/admin/users/{$target->uuid}/ban", ['reason' => 'teste'])
            ->assertStatus(200);
    }
}
