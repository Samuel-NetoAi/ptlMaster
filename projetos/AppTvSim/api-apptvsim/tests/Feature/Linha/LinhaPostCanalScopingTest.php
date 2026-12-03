<?php

namespace Tests\Feature\Linha;

use App\Models\Canal;
use App\Models\LinhaPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Fase 2 do rollout de canal_id (07/08, ver
 * .specs/canais-multi-tenant-painel-inicial.md, linhas 46/223-233):
 * linha_posts ganhou canal_id próprio. LinhaController::toggleLike passou a
 * resolver {post} manualmente — SubstituteBindings roda antes de
 * resolve.canal, então o binding implícito resolveria o post antes do
 * CanalScope saber o canal da request.
 */
class LinhaPostCanalScopingTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_feed_nao_lista_post_de_outro_canal(): void
    {
        $doCanalAtivo = LinhaPost::factory()->create(['canal_id' => $this->defaultCanal->id]);
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);

        $response = $this->actingAs($this->user)->getJson('/api/linha/feed');

        $response->assertOk();
        $ids = collect($response->json('data'))->pluck('id');
        $this->assertSame([$doCanalAtivo->uuid], $ids->all());
    }

    public function test_toggle_like_de_post_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $post = LinhaPost::factory()->create(['canal_id' => $outroCanal->id]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/{$post->uuid}/like")
            ->assertStatus(404);

        $this->assertDatabaseCount('linha_post_likes', 0);
    }

    public function test_usuario_do_mesmo_canal_ainda_consegue_curtir(): void
    {
        $post = LinhaPost::factory()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->user)
            ->postJson("/api/linha/{$post->uuid}/like")
            ->assertOk()
            ->assertJsonPath('data.liked', true);
    }
}
