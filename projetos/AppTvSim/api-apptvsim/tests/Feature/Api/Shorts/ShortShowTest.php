<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Content;
use App\Models\ShortLike;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class ShortShowTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_short_publicado_e_visivel_com_likes_e_user_liked_corretos(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short-show',
        ]);
        ShortLike::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
        ]);
        ShortLike::query()->create([
            'content_id' => $short->id,
            'user_id' => User::factory()->create()->id,
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/shorts/{$short->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.id', $short->uuid)
            ->assertJsonPath('data.likes_count', 2)
            ->assertJsonPath('data.user_liked', true);
    }

    public function test_short_com_conteudo_relacionado_retorna_no_payload(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $filme = Content::factory()->movie()->create(['title' => 'Filme Relacionado']);
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short-related',
            'related_content_id' => $filme->id,
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/shorts/{$short->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.related_content.id', $filme->uuid)
            ->assertJsonPath('data.related_content.title', 'Filme Relacionado')
            ->assertJsonPath('data.related_content.type', 'movie');
    }

    public function test_short_sem_conteudo_relacionado_retorna_null(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short-no-related',
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/shorts/{$short->uuid}");

        $response->assertStatus(200)->assertJsonPath('data.related_content', null);
    }

    public function test_short_nao_publicado_retorna_404(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-draft',
            'is_published' => false,
        ]);

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_short_deletado_retorna_404(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-deleted',
        ]);
        $short->delete();

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_uuid_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/shorts/00000000-0000-0000-0000-000000000000')
            ->assertStatus(404);
    }

    public function test_uuid_de_filme_retorna_404(): void
    {
        $movie = Content::factory()->movie()->create();

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$movie->uuid}")
            ->assertStatus(404);
    }

    public function test_sem_token_retorna_401(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-noauth',
        ]);

        $this->getJson("/api/shorts/{$short->uuid}")
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }
}
