<?php

namespace Tests\Feature\Linha;

use App\Models\LinhaPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class LinhaFeedTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    // ── Feed ─────────────────────────────────────────────────────────────────

    public function test_feed_lista_posts_mais_recente_primeiro(): void
    {
        $older = LinhaPost::factory()->create(['created_at' => now()->subHours(2)]);
        $newer = LinhaPost::factory()->create(['created_at' => now()]);

        $response = $this->actingAs($this->user)->getJson('/api/linha/feed');

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertSame($newer->uuid, $ids->first());
        $this->assertSame($older->uuid, $ids->last());
    }

    public function test_feed_paginacao_cursor(): void
    {
        LinhaPost::factory()->count(5)->create();

        $first = $this->actingAs($this->user)->getJson('/api/linha/feed?per_page=2');
        $first->assertOk();
        $this->assertCount(2, $first->json('data'));
        $this->assertTrue($first->json('meta.has_more'));

        $cursor = $first->json('meta.next_cursor');
        $second = $this->actingAs($this->user)->getJson("/api/linha/feed?per_page=2&cursor={$cursor}");

        $firstIds = collect($first->json('data'))->pluck('id');
        $secondIds = collect($second->json('data'))->pluck('id');
        $this->assertEmpty($firstIds->intersect($secondIds));
    }

    public function test_feed_vazio_retorna_lista_vazia(): void
    {
        $response = $this->actingAs($this->user)->getJson('/api/linha/feed');

        $response->assertOk();
        $this->assertEmpty($response->json('data'));
        $this->assertFalse($response->json('meta.has_more'));
    }

    public function test_feed_sem_token_retorna_401(): void
    {
        $this->getJson('/api/linha/feed')->assertStatus(401);
    }

    // ── Curtir ───────────────────────────────────────────────────────────────

    public function test_curtir_e_descurtir_altera_contagem(): void
    {
        $post = LinhaPost::factory()->create();

        $like = $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/like");
        $like->assertOk()
            ->assertJsonPath('data.liked', true)
            ->assertJsonPath('data.likes_count', 1);

        $unlike = $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/like");
        $unlike->assertOk()
            ->assertJsonPath('data.liked', false)
            ->assertJsonPath('data.likes_count', 0);

        $this->assertDatabaseCount('linha_post_likes', 0);
    }

    public function test_double_tap_nao_duplica_curtida(): void
    {
        $post = LinhaPost::factory()->create();

        $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/like")->assertOk();

        $this->assertDatabaseCount('linha_post_likes', 1);
    }

    public function test_curtida_e_por_usuario(): void
    {
        $post = LinhaPost::factory()->create();
        $otherUser = User::factory()->create();

        $this->actingAs($this->user)->postJson("/api/linha/{$post->uuid}/like")->assertOk();

        $feedForOther = $this->actingAs($otherUser)->getJson('/api/linha/feed');
        $feedForOther->assertOk()
            ->assertJsonPath('data.0.likes_count', 1)
            ->assertJsonPath('data.0.user_liked', false);

        $feedForLiker = $this->actingAs($this->user)->getJson('/api/linha/feed');
        $feedForLiker->assertOk()
            ->assertJsonPath('data.0.likes_count', 1)
            ->assertJsonPath('data.0.user_liked', true);
    }

    public function test_curtir_post_inexistente_retorna_404(): void
    {
        $this->actingAs($this->user)->postJson('/api/linha/'.Str::uuid().'/like')
            ->assertStatus(404);
    }

    public function test_curtir_sem_token_retorna_401(): void
    {
        $post = LinhaPost::factory()->create();

        $this->postJson("/api/linha/{$post->uuid}/like")->assertStatus(401);
    }
}
