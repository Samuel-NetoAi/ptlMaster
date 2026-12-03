<?php

namespace Tests\Feature\Communities;

use App\Models\Canal;
use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\CommunityPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Fase 2 do rollout de canal_id (07/08) — ver CommunityCanalScopingTest.
 * community_posts ganhou canal_id próprio; CommunityPostController passou a
 * resolver {community}/{post} manualmente.
 */
class CommunityPostCanalScopingTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    private function joinCommunity(Community $community, User $user): void
    {
        $member = new CommunityMember([
            'community_id' => $community->id,
            'user_id' => $user->id,
            'role' => 'member',
            'status' => 'active',
        ]);
        $member->canal_id = $community->canal_id;
        $member->save();
    }

    public function test_index_de_posts_de_comunidade_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $community = Community::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}/posts")
            ->assertStatus(404);
    }

    public function test_trending_de_comunidade_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $community = Community::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}/posts/trending")
            ->assertStatus(404);
    }

    public function test_register_view_de_post_de_outro_canal_retorna_404(): void
    {
        // Comunidade do canal ativo (o usuário é membro dela), mas o post
        // pertence a outro canal — resolveCommunity resolve normal, mas o
        // lookup manual do CommunityPost por uuid já filtra pelo CanalScope
        // antes mesmo do cross-check community_id existente no controller.
        $community = Community::factory()->create(['canal_id' => $this->defaultCanal->id]);
        $this->joinCommunity($community, $this->user);

        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $postDeOutroCanal = CommunityPost::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->postJson("/api/communities/{$community->uuid}/posts/{$postDeOutroCanal->uuid}/view")
            ->assertStatus(404);

        $this->assertDatabaseCount('community_post_views', 0);
    }

    public function test_usuario_do_mesmo_canal_ainda_consegue_listar_e_ver_tendencia(): void
    {
        $community = Community::factory()->create(['canal_id' => $this->defaultCanal->id]);
        $this->joinCommunity($community, $this->user);
        CommunityPost::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'community_id' => $community->id,
        ]);

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}/posts")
            ->assertOk();

        $this->actingAs($this->user)
            ->getJson("/api/communities/{$community->uuid}/posts/trending")
            ->assertOk();
    }
}
