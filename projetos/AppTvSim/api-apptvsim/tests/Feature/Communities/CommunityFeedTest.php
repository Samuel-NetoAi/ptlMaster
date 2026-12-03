<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CommunityFeedTest extends TestCase
{
    use RefreshDatabase;

    private User $member;

    private Community $community;

    protected function setUp(): void
    {
        parent::setUp();
        $this->member = User::factory()->create();
        $this->community = Community::factory()->create();
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $this->member->id,
            'role' => 'member',
            'status' => 'active',
        ]);
    }

    // ── Publicar ─────────────────────────────────────────────────────────────

    public function test_membro_publica_post_com_texto(): void
    {
        $response = $this->actingAs($this->member)->postJson(
            "/api/communities/{$this->community->uuid}/posts",
            ['body' => 'Olá comunidade!']
        );

        $response->assertStatus(201)
            ->assertJsonPath('data.body', 'Olá comunidade!')
            ->assertJsonPath('data.views_count', 0)
            ->assertJsonPath('data.user.id', $this->member->uuid);
    }

    public function test_membro_publica_post_so_com_midia(): void
    {
        $response = $this->actingAs($this->member)->postJson(
            "/api/communities/{$this->community->uuid}/posts",
            ['media_url' => 'https://exemplo.com/foto.jpg', 'media_type' => 'image']
        );

        $response->assertStatus(201)
            ->assertJsonPath('data.media_url', 'https://exemplo.com/foto.jpg')
            ->assertJsonPath('data.media_type', 'image');
    }

    public function test_post_sem_body_e_sem_midia_retorna_422(): void
    {
        $this->actingAs($this->member)->postJson("/api/communities/{$this->community->uuid}/posts", [])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_media_url_sem_media_type_retorna_422(): void
    {
        $this->actingAs($this->member)->postJson(
            "/api/communities/{$this->community->uuid}/posts",
            ['media_url' => 'https://exemplo.com/foto.jpg']
        )->assertStatus(422)->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_nao_membro_nao_publica(): void
    {
        $outsider = User::factory()->create();

        $this->actingAs($outsider)->postJson(
            "/api/communities/{$this->community->uuid}/posts",
            ['body' => 'Invasor']
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_membro_pendente_nao_publica(): void
    {
        $pending = User::factory()->create();
        CommunityMember::create([
            'community_id' => $this->community->id,
            'user_id' => $pending->id,
            'role' => 'member',
            'status' => 'requested',
        ]);

        $this->actingAs($pending)->postJson(
            "/api/communities/{$this->community->uuid}/posts",
            ['body' => 'Ainda não sou membro']
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    // ── Linha ────────────────────────────────────────────────────────────────

    public function test_linha_lista_mais_recente_primeiro(): void
    {
        $older = CommunityPost::factory()->create([
            'community_id' => $this->community->id,
            'created_at' => now()->subHours(2),
        ]);
        $newer = CommunityPost::factory()->create([
            'community_id' => $this->community->id,
            'created_at' => now(),
        ]);

        $response = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts");

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertSame($newer->uuid, $ids->first());
        $this->assertSame($older->uuid, $ids->last());
    }

    public function test_linha_nao_vaza_posts_de_outra_comunidade(): void
    {
        $otherCommunity = Community::factory()->create();
        $otherPost = CommunityPost::factory()->create(['community_id' => $otherCommunity->id]);
        CommunityPost::factory()->create(['community_id' => $this->community->id]);

        $response = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts");

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertFalse($ids->contains($otherPost->uuid));
    }

    public function test_linha_paginacao_cursor(): void
    {
        CommunityPost::factory()->count(5)->create(['community_id' => $this->community->id]);

        $first = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts?per_page=2");
        $first->assertOk();
        $this->assertCount(2, $first->json('data'));
        $this->assertTrue($first->json('meta.has_more'));

        $cursor = $first->json('meta.next_cursor');
        $second = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts?per_page=2&cursor={$cursor}");

        $firstIds = collect($first->json('data'))->pluck('id');
        $secondIds = collect($second->json('data'))->pluck('id');
        $this->assertEmpty($firstIds->intersect($secondIds));
    }

    public function test_linha_nao_membro_retorna_403(): void
    {
        $outsider = User::factory()->create();

        $this->actingAs($outsider)->getJson("/api/communities/{$this->community->uuid}/posts")
            ->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    // ── Tendências ───────────────────────────────────────────────────────────

    public function test_tendencias_ranqueia_por_engajamento(): void
    {
        $popular = CommunityPost::factory()->create(['community_id' => $this->community->id]);
        $unpopular = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        foreach (range(1, 5) as $i) {
            CommunityPostView::create([
                'community_post_id' => $popular->id,
                'user_id' => User::factory()->create()->id,
                'view_date' => now()->toDateString(),
                'viewed_at' => now(),
            ]);
        }
        CommunityPostView::create([
            'community_post_id' => $unpopular->id,
            'user_id' => User::factory()->create()->id,
            'view_date' => now()->toDateString(),
            'viewed_at' => now(),
        ]);

        $response = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts/trending");

        $ids = collect($response->json('data'))->pluck('post.id');
        $this->assertSame($popular->uuid, $ids->first());
    }

    public function test_tendencias_post_sem_view_nao_aparece(): void
    {
        $withView = CommunityPost::factory()->create(['community_id' => $this->community->id]);
        $withoutView = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        CommunityPostView::create([
            'community_post_id' => $withView->id,
            'user_id' => User::factory()->create()->id,
            'view_date' => now()->toDateString(),
            'viewed_at' => now(),
        ]);

        $response = $this->actingAs($this->member)->getJson("/api/communities/{$this->community->uuid}/posts/trending");

        $ids = collect($response->json('data'))->pluck('post.id');
        $this->assertTrue($ids->contains($withView->uuid));
        $this->assertFalse($ids->contains($withoutView->uuid));
    }

    public function test_tendencias_nao_membro_retorna_403(): void
    {
        $outsider = User::factory()->create();

        $this->actingAs($outsider)->getJson("/api/communities/{$this->community->uuid}/posts/trending")
            ->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    // ── Registrar view ───────────────────────────────────────────────────────

    public function test_registrar_view_incrementa_contagem(): void
    {
        $post = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        $response = $this->actingAs($this->member)->postJson(
            "/api/communities/{$this->community->uuid}/posts/{$post->uuid}/view"
        );

        $response->assertOk()->assertJsonPath('data.views_count', 1);
    }

    public function test_registrar_view_idempotente_no_mesmo_dia(): void
    {
        $post = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        $this->actingAs($this->member)->postJson("/api/communities/{$this->community->uuid}/posts/{$post->uuid}/view");
        $second = $this->actingAs($this->member)->postJson("/api/communities/{$this->community->uuid}/posts/{$post->uuid}/view");

        $second->assertOk()->assertJsonPath('data.views_count', 1);
        $this->assertDatabaseCount('community_post_views', 1);
    }

    public function test_registrar_view_post_de_outra_comunidade_retorna_404(): void
    {
        $otherCommunity = Community::factory()->create();
        $otherPost = CommunityPost::factory()->create(['community_id' => $otherCommunity->id]);

        $this->actingAs($this->member)->postJson(
            "/api/communities/{$this->community->uuid}/posts/{$otherPost->uuid}/view"
        )->assertStatus(404);

        $this->assertDatabaseCount('community_post_views', 0);
    }

    public function test_registrar_view_nao_membro_retorna_403(): void
    {
        $outsider = User::factory()->create();
        $post = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        $this->actingAs($outsider)->postJson(
            "/api/communities/{$this->community->uuid}/posts/{$post->uuid}/view"
        )->assertStatus(403)->assertJsonPath('error.code', 'FORBIDDEN');
    }

    // ── Erros comuns ─────────────────────────────────────────────────────────

    public function test_comunidade_inexistente_retorna_404_em_todos_endpoints(): void
    {
        $badUuid = Str::uuid();

        $this->actingAs($this->member)->postJson("/api/communities/{$badUuid}/posts", ['body' => 'x'])->assertStatus(404);
        $this->actingAs($this->member)->getJson("/api/communities/{$badUuid}/posts")->assertStatus(404);
        $this->actingAs($this->member)->getJson("/api/communities/{$badUuid}/posts/trending")->assertStatus(404);
        $this->actingAs($this->member)->postJson("/api/communities/{$badUuid}/posts/{$badUuid}/view")->assertStatus(404);
    }

    public function test_sem_token_retorna_401_em_todos_endpoints(): void
    {
        $post = CommunityPost::factory()->create(['community_id' => $this->community->id]);

        $this->postJson("/api/communities/{$this->community->uuid}/posts", ['body' => 'x'])->assertStatus(401);
        $this->getJson("/api/communities/{$this->community->uuid}/posts")->assertStatus(401);
        $this->getJson("/api/communities/{$this->community->uuid}/posts/trending")->assertStatus(401);
        $this->postJson("/api/communities/{$this->community->uuid}/posts/{$post->uuid}/view")->assertStatus(401);
    }
}
