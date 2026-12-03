<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class ShortViewTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePlayerTvSimPlaybackDefaults();
        $this->user = User::factory()->create();
    }

    public function test_registro_de_view_tem_throttle_ativo(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$short->uuid}/view")
            ->assertOk()
            ->assertHeader('X-RateLimit-Limit');
    }

    public function test_view_e_like_dividem_o_mesmo_limite_de_reacao(): void
    {
        // Sem teto da pra inflar view/like em loop, e esses contadores
        // alimentam o trending e o dashboard admin — integridade de metrica,
        // nao so spam. As duas rotas dividem um balde so pra o atacante nao
        // alternar entre elas e dobrar o teto por minuto.
        $short = Content::factory()->create(['type' => 'short']);

        for ($i = 0; $i < 60; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/shorts/{$short->uuid}/view")
                ->assertOk();
        }

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$short->uuid}/view")
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$short->uuid}/like")
            ->assertStatus(429);
    }

    public function test_limite_de_reacao_e_por_usuario(): void
    {
        // Chave por usuario, nao por IP: quem infla metrica nao pode derrubar
        // o feed de terceiros (em teste todos compartilham 127.0.0.1).
        $short = Content::factory()->create(['type' => 'short']);
        $outro = User::factory()->create();

        for ($i = 0; $i < 60; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/shorts/{$short->uuid}/view")
                ->assertOk();
        }
        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$short->uuid}/view")
            ->assertStatus(429);

        $this->actingAs($outro)
            ->postJson("/api/shorts/{$short->uuid}/view")
            ->assertOk();
    }

    public function test_registra_view_e_reflete_no_feed(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-short']);

        $response = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/view");
        $response->assertOk()
            ->assertJsonPath('data.views_count', 1);

        $feed = $this->actingAs($this->user)->getJson('/api/shorts/feed');
        $feed->assertOk()->assertJsonPath('data.0.views_count', 1);
    }

    public function test_mesmo_usuario_no_mesmo_dia_nao_infla_contagem(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/view")->assertOk();
        $second = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/view");

        $second->assertOk()->assertJsonPath('data.views_count', 1);
        $this->assertDatabaseCount('content_views', 1);
    }

    public function test_usuarios_diferentes_contam_separadamente(): void
    {
        $short = Content::factory()->create(['type' => 'short']);
        $otherUser = User::factory()->create();

        $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/view")->assertOk();
        $response = $this->actingAs($otherUser)->postJson("/api/shorts/{$short->uuid}/view");

        $response->assertOk()->assertJsonPath('data.views_count', 2);
    }

    public function test_404_para_conteudo_que_nao_e_short(): void
    {
        $movie = Content::factory()->movie()->create();

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$movie->uuid}/view")
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_sem_token_retorna_401(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $this->postJson("/api/shorts/{$short->uuid}/view")
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }
}
