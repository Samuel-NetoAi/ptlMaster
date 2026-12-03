<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CommunityControllerTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    // ── Criar ────────────────────────────────────────────────────────────────

    public function test_cria_comunidade_e_criador_vira_admin(): void
    {
        $response = $this->actingAs($this->user)->postJson('/api/communities', [
            'name' => 'Fãs de Jerusa Defende',
            'description' => 'Comunidade oficial',
            'visibility' => 'private',
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.name', 'Fãs de Jerusa Defende')
            ->assertJsonPath('data.visibility', 'private')
            ->assertJsonPath('data.member_count', 1)
            ->assertJsonPath('data.is_admin', true);

        $communityId = Community::where('name', 'Fãs de Jerusa Defende')->first()->id;

        $this->assertDatabaseHas('community_members', [
            'community_id' => $communityId,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);
    }

    public function test_criar_sem_name_retorna_422(): void
    {
        $this->actingAs($this->user)->postJson('/api/communities', [])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_criar_sem_visibility_usa_default_public(): void
    {
        $this->actingAs($this->user)->postJson('/api/communities', ['name' => 'Comunidade Pública'])
            ->assertStatus(201)
            ->assertJsonPath('data.visibility', 'public');
    }

    public function test_criar_sem_token_retorna_401(): void
    {
        $this->postJson('/api/communities', ['name' => 'Sem Token'])
            ->assertStatus(401);
    }

    // ── Consultar ────────────────────────────────────────────────────────────

    public function test_show_retorna_dados_da_comunidade(): void
    {
        $community = Community::factory()->create(['name' => 'Comunidade X']);

        $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}")
            ->assertOk()
            ->assertJsonPath('data.id', $community->uuid)
            ->assertJsonPath('data.name', 'Comunidade X');
    }

    public function test_show_uuid_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)->getJson('/api/communities/'.Str::uuid())
            ->assertStatus(404);
    }

    public function test_show_is_admin_true_para_admin_false_para_outros(): void
    {
        $community = Community::factory()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);
        $outsider = User::factory()->create();

        $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}")
            ->assertJsonPath('data.is_admin', true);

        $this->actingAs($outsider)->getJson("/api/communities/{$community->uuid}")
            ->assertJsonPath('data.is_admin', false);
    }

    // ── Editar ───────────────────────────────────────────────────────────────

    public function test_admin_edita_nome_descricao_visibilidade(): void
    {
        $community = Community::factory()->create([
            'name' => 'Nome Antigo',
            'description' => 'Descrição antiga',
            'visibility' => 'public',
        ]);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'name' => 'Nome Novo',
            'description' => 'Descrição nova',
            'visibility' => 'private',
        ])->assertOk()
            ->assertJsonPath('data.name', 'Nome Novo')
            ->assertJsonPath('data.description', 'Descrição nova')
            ->assertJsonPath('data.visibility', 'private');

        $this->assertDatabaseHas('communities', [
            'id' => $community->id,
            'name' => 'Nome Novo',
            'visibility' => 'private',
        ]);
    }

    public function test_edicao_parcial_preserva_campos_nao_enviados(): void
    {
        $community = Community::factory()->create([
            'name' => 'Nome Original',
            'description' => 'Descrição original',
        ]);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'name' => 'Só o Nome Mudou',
        ])->assertOk();

        $this->assertDatabaseHas('communities', [
            'id' => $community->id,
            'name' => 'Só o Nome Mudou',
            'description' => 'Descrição original',
        ]);
    }

    public function test_membro_comum_nao_pode_editar(): void
    {
        $community = Community::factory()->create(['name' => 'Protegida']);
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'active',
        ]);

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'name' => 'Hackeando',
        ])->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');

        $this->assertDatabaseHas('communities', ['id' => $community->id, 'name' => 'Protegida']);
    }

    public function test_nao_membro_nao_pode_editar(): void
    {
        $community = Community::factory()->create();

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'name' => 'Invasor',
        ])->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_admin_convite_pendente_nao_pode_editar(): void
    {
        $community = Community::factory()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'invited',
        ]);

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'name' => 'Ainda não aceitei',
        ])->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_editar_uuid_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)->putJson('/api/communities/'.Str::uuid(), [
            'name' => 'Não existe',
        ])->assertStatus(404);
    }

    public function test_editar_visibility_invalida_retorna_422(): void
    {
        $community = Community::factory()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'admin',
            'status' => 'active',
        ]);

        $this->actingAs($this->user)->putJson("/api/communities/{$community->uuid}", [
            'visibility' => 'invalida',
        ])->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_editar_sem_token_retorna_401(): void
    {
        $community = Community::factory()->create();

        $this->putJson("/api/communities/{$community->uuid}", ['name' => 'Sem token'])
            ->assertStatus(401);
    }
}
