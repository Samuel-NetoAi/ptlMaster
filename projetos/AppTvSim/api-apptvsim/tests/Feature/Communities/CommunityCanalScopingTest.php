<?php

namespace Tests\Feature\Communities;

use App\Models\Canal;
use App\Models\Community;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Fase 2 do rollout de canal_id (07/08, ver
 * .specs/canais-multi-tenant-painel-inicial.md, linhas 46/223-233):
 * communities ganhou canal_id próprio. CommunityController passou a resolver
 * {community} manualmente em vez de route-model binding — SubstituteBindings
 * roda antes de resolve.canal, então o binding implícito resolveria a
 * comunidade antes do CanalScope saber o canal da request (mesmo achado que
 * motivou o fix de ShortComment em 2026-08-06).
 */
class CommunityCanalScopingTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    private function createCommunityInOtherCanal(): Community
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);

        return Community::factory()->create(['canal_id' => $outroCanal->id]);
    }

    public function test_show_de_comunidade_de_outro_canal_retorna_404(): void
    {
        $community = $this->createCommunityInOtherCanal();

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}")
            ->assertStatus(404);
    }

    public function test_join_de_comunidade_de_outro_canal_retorna_404(): void
    {
        $community = $this->createCommunityInOtherCanal();

        $this->actingAs($this->user)
            ->postJson("/api/communities/{$community->uuid}/join")
            ->assertStatus(404);

        $this->assertDatabaseCount('community_members', 0);
    }

    public function test_update_de_comunidade_de_outro_canal_retorna_404(): void
    {
        $community = $this->createCommunityInOtherCanal();

        $this->actingAs($this->user)
            ->putJson("/api/communities/{$community->uuid}", ['name' => 'Nome forjado'])
            ->assertStatus(404);

        $this->assertDatabaseHas('communities', ['id' => $community->id, 'name' => $community->name]);
    }

    public function test_index_nao_lista_comunidade_de_outro_canal(): void
    {
        $doCanalAtivo = Community::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'name' => 'Comunidade do canal ativo',
        ]);
        $this->createCommunityInOtherCanal();

        $response = $this->actingAs($this->user)->getJson('/api/communities');

        $response->assertOk();
        $ids = collect($response->json('data'))->pluck('id');
        $this->assertTrue($ids->contains($doCanalAtivo->uuid));
        $this->assertCount(1, $ids);
    }

    public function test_usuario_do_mesmo_canal_ainda_consegue_ver_e_entrar(): void
    {
        $community = Community::factory()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}")
            ->assertOk()
            ->assertJsonPath('data.id', $community->uuid);

        $this->actingAs($this->user)
            ->postJson("/api/communities/{$community->uuid}/join")
            ->assertStatus(201);
    }
}
