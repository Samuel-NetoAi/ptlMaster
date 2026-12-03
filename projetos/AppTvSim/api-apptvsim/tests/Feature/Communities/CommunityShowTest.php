<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CommunityShowTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_comunidade_publica_e_visivel_para_qualquer_usuario_autenticado(): void
    {
        $community = Community::factory()->create();

        $response = $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}");

        $response->assertStatus(200)->assertJsonPath('data.id', $community->uuid);
    }

    public function test_comunidade_privada_e_visivel_para_membro_ativo(): void
    {
        $community = Community::factory()->private()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'active',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}");

        $response->assertStatus(200)->assertJsonPath('data.id', $community->uuid);
    }

    public function test_comunidade_privada_retorna_403_para_nao_membro(): void
    {
        $community = Community::factory()->private()->create();

        $response = $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}");

        $response->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_comunidade_privada_retorna_403_para_membro_com_status_requested(): void
    {
        $community = Community::factory()->private()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'requested',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}");

        $response->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_comunidade_privada_retorna_403_para_membro_com_status_invited(): void
    {
        $community = Community::factory()->private()->create();
        CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => $this->user->id,
            'role' => 'member',
            'status' => 'invited',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/communities/{$community->uuid}");

        $response->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_comunidade_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)->getJson('/api/communities/'.Str::uuid())
            ->assertStatus(404);
    }

    public function test_sem_token_retorna_401(): void
    {
        $community = Community::factory()->create();

        $this->getJson("/api/communities/{$community->uuid}")
            ->assertStatus(401);
    }
}
