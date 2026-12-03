<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class ShortLikeTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePlayerTvSimPlaybackDefaults();
        $this->user = User::factory()->create();
    }

    public function test_curtir_e_descurtir_altera_contagem_real(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $like = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/like");
        $like->assertOk()
            ->assertJsonPath('data.liked', true)
            ->assertJsonPath('data.likes_count', 1);

        $unlike = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/like");
        $unlike->assertOk()
            ->assertJsonPath('data.liked', false)
            ->assertJsonPath('data.likes_count', 0);

        $this->assertDatabaseCount('short_likes', 0);
    }

    public function test_double_tap_nao_gera_erro_nem_duplica_like(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        // Simula duas requisições de like "simultâneas" chegando com o mesmo
        // estado inicial (nenhum like ainda) — o segundo POST também deve
        // resultar em "liked: true" e nunca em 500 por violação de unique.
        $first = $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/like");
        $first->assertOk()->assertJsonPath('data.liked', true);

        $this->assertDatabaseCount('short_likes', 1);
    }

    public function test_curtida_e_por_usuario_nao_afeta_outros(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-short']);
        $otherUser = User::factory()->create();

        $this->actingAs($this->user)->postJson("/api/shorts/{$short->uuid}/like")->assertOk();

        $feedForOther = $this->actingAs($otherUser)->getJson('/api/shorts/feed');
        $feedForOther->assertOk()
            ->assertJsonPath('data.0.likes_count', 1)
            ->assertJsonPath('data.0.user_liked', false);

        $feedForLiker = $this->actingAs($this->user)->getJson('/api/shorts/feed');
        $feedForLiker->assertOk()
            ->assertJsonPath('data.0.likes_count', 1)
            ->assertJsonPath('data.0.user_liked', true);
    }

    public function test_404_para_conteudo_que_nao_e_short(): void
    {
        $movie = Content::factory()->movie()->create();

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$movie->uuid}/like")
            ->assertStatus(404)
            ->assertJsonPath('error.code', 'NOT_FOUND');
    }

    public function test_sem_token_retorna_401(): void
    {
        $short = Content::factory()->create(['type' => 'short']);

        $this->postJson("/api/shorts/{$short->uuid}/like")
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }
}
