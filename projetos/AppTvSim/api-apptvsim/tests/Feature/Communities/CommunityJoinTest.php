<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CommunityJoinTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_entra_direto_em_comunidade_publica(): void
    {
        $community = Community::factory()->create();

        $response = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $response->assertStatus(201)
            ->assertJsonPath('data.community_id', $community->uuid)
            ->assertJsonPath('data.role', 'member')
            ->assertJsonPath('data.status', 'active');
        $this->assertNotNull($response->json('data.joined_at'));

        $this->assertDatabaseHas('community_members', [
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'active',
        ]);
    }

    public function test_entrar_novamente_em_comunidade_publica_e_idempotente(): void
    {
        $community = Community::factory()->create();

        $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join")->assertStatus(201);
        $second = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $second->assertStatus(200)->assertJsonPath('data.status', 'active');
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_solicita_entrada_em_comunidade_privada(): void
    {
        $community = Community::factory()->private()->create();

        $response = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $response->assertStatus(201)
            ->assertJsonPath('data.status', 'requested')
            ->assertJsonPath('data.joined_at', null);

        $this->assertDatabaseHas('community_members', [
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'requested',
        ]);
    }

    public function test_solicitar_novamente_em_comunidade_privada_e_idempotente(): void
    {
        $community = Community::factory()->private()->create();

        $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join")->assertStatus(201);
        $second = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $second->assertStatus(200)->assertJsonPath('data.status', 'requested');
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_aceita_convite_pendente(): void
    {
        $community = Community::factory()->private()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'invited',
        ]);

        $response = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $response->assertStatus(200)->assertJsonPath('data.status', 'active');
        $this->assertNotNull($response->json('data.joined_at'));
        $this->assertDatabaseHas('community_members', [
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'status' => 'active',
        ]);
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_criador_chamando_join_na_propria_comunidade_e_idempotente(): void
    {
        $response = $this->actingAs($this->user)->postJson('/api/communities', ['name' => 'Minha Comunidade']);
        $communityUuid = $response->json('data.id');

        $join = $this->actingAs($this->user)->postJson("/api/communities/{$communityUuid}/join");

        $join->assertStatus(200)
            ->assertJsonPath('data.role', 'admin')
            ->assertJsonPath('data.status', 'active');
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_role_sempre_member_em_novo_join(): void
    {
        $public = Community::factory()->create();
        $private = Community::factory()->private()->create();

        $this->actingAs($this->user)->postJson("/api/communities/{$public->uuid}/join")
            ->assertJsonPath('data.role', 'member');

        $otherUser = User::factory()->create();
        $this->actingAs($otherUser)->postJson("/api/communities/{$private->uuid}/join")
            ->assertJsonPath('data.role', 'member');
    }

    public function test_double_tap_nao_duplica_nem_da_erro(): void
    {
        $community = Community::factory()->create();

        $first = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");
        $second = $this->actingAs($this->user)->postJson("/api/communities/{$community->uuid}/join");

        $first->assertSuccessful();
        $second->assertSuccessful();
        $this->assertDatabaseCount('community_members', 1);
    }

    public function test_comunidade_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)->postJson('/api/communities/'.Str::uuid().'/join')
            ->assertStatus(404);
    }

    public function test_sem_token_retorna_401(): void
    {
        $community = Community::factory()->create();

        $this->postJson("/api/communities/{$community->uuid}/join")
            ->assertStatus(401);
    }
}
