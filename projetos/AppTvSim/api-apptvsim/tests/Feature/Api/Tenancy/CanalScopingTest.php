<?php

namespace Tests\Feature\Api\Tenancy;

use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Scopes\CanalScope;
use App\Models\Season;
use App\Models\ShortComment;
use App\Models\User;
use App\Models\WatchlistItem;
use App\Models\WatchProgress;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

/**
 * Isolamento cross-canal — o cerne da tenancy. `$this->defaultCanal` (ver
 * Tests\TestCase) é o canal A implícito de todo teste; aqui criamos um canal
 * B explícito e provamos que nada de A vaza sob o header de B (e vice-versa).
 * Cobre a matriz IDOR e a auditoria #1/#2 de
 * .specs/canais-multi-tenant-painel-inicial.md.
 */
class CanalScopingTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $user;

    private Canal $canalB;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePlayerTvSimPlaybackDefaults();
        $this->user = User::factory()->create();
        $this->canalB = Canal::factory()->create(['slug' => 'canal-b']);
    }

    public function test_conteudo_do_canal_b_nao_aparece_no_catalogo_do_canal_a(): void
    {
        $categoryB = Category::factory()->create(['canal_id' => $this->canalB->id, 'slug' => 'cat-b']);
        $contentB = Content::factory()->create(['canal_id' => $this->canalB->id, 'title' => 'Filme do B']);
        $categoryB->contents()->attach($contentB->id, ['display_order' => 10]);

        // Sob o canal A (default do teste): a categoria do B nem aparece.
        $responseA = $this->actingAs($this->user)->getJson('/api/catalog');
        $slugsA = collect($responseA->json('data'))->pluck('category.slug')->all();
        $this->assertNotContains('cat-b', $slugsA);

        // Sob o canal B: a categoria aparece com o conteúdo do B dentro.
        $responseB = $this->actingAs($this->user)
            ->getJson('/api/catalog', ['X-Canal' => $this->canalB->uuid]);
        $catalogB = collect($responseB->json('data'))->firstWhere('category.slug', 'cat-b');
        $this->assertNotNull($catalogB);
        $titles = collect($catalogB['items'])->pluck('title')->all();
        $this->assertContains('Filme do B', $titles);
    }

    public function test_content_show_de_outro_canal_retorna_404_idor(): void
    {
        $contentB = Content::factory()->create(['canal_id' => $this->canalB->id]);

        // Canal A (default) pedindo um id que só existe no B — nunca 200.
        $this->actingAs($this->user)
            ->getJson("/api/content/{$contentB->uuid}")
            ->assertStatus(404);

        // Sob o header certo, o mesmo id resolve normalmente.
        $this->actingAs($this->user)
            ->getJson("/api/content/{$contentB->uuid}", ['X-Canal' => $this->canalB->uuid])
            ->assertStatus(200);
    }

    public function test_playback_de_outro_canal_retorna_404_idor(): void
    {
        // Auditoria #2 (crítica): não dá pra assinar URL de vídeo de outro canal.
        $contentB = Content::factory()->movie()->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($this->user)
            ->postJson("/api/playback/{$contentB->uuid}/url")
            ->assertStatus(404);
    }

    public function test_watchlist_e_isolada_por_canal(): void
    {
        $contentB = Content::factory()->movie()->create(['canal_id' => $this->canalB->id]);

        // canal_id não é mass-assignable (de propósito — auditoria #3), então
        // não dá pra passar no array de create(); atribuído por fora antes do
        // save(), simulando o item pertencer ao canal B (sem isso, herdaria
        // o contexto ambiente do teste, que é o canal A/default).
        $item = new WatchlistItem([
            'user_id' => $this->user->id,
            'content_id' => $contentB->uuid,
        ]);
        $item->canal_id = $this->canalB->id;
        $item->save();

        // Sob o canal A, a watchlist do usuário está vazia — o item pertence ao B.
        $this->actingAs($this->user)
            ->getJson('/api/watchlist')
            ->assertOk()
            ->assertJsonPath('meta.total', 0);

        $this->actingAs($this->user)
            ->getJson('/api/watchlist', ['X-Canal' => $this->canalB->uuid])
            ->assertOk()
            ->assertJsonPath('meta.total', 1);
    }

    public function test_progress_e_isolado_por_canal(): void
    {
        $contentB = Content::factory()->movie()->create(['canal_id' => $this->canalB->id]);

        // Mesmo raciocínio do teste de watchlist acima: canal_id atribuído
        // por fora, não mass-assignable.
        $progress = new WatchProgress([
            'user_id' => $this->user->id,
            'content_id' => $contentB->id,
            'position_seconds' => 120,
            'completed' => false,
        ]);
        $progress->canal_id = $this->canalB->id;
        $progress->save();

        $this->actingAs($this->user)
            ->getJson('/api/progress')
            ->assertOk()
            ->assertJsonPath('meta.total', 0);

        $this->actingAs($this->user)
            ->getJson('/api/progress', ['X-Canal' => $this->canalB->uuid])
            ->assertOk()
            ->assertJsonPath('meta.total', 1);
    }

    public function test_canal_id_no_corpo_da_request_e_ignorado_mass_assignment(): void
    {
        // Auditoria #3: canal_id não é mass-assignable — mandar um canal_id
        // arbitrário no body não move o registro pra outro canal.
        $content = Content::factory()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->user)->postJson('/api/watchlist', [
            'content_id' => $content->uuid,
            'canal_id' => $this->canalB->id,
        ])->assertOk();

        $item = WatchlistItem::query()->where('user_id', $this->user->id)->first();
        $this->assertSame($this->defaultCanal->id, $item->canal_id);
        $this->assertNotSame($this->canalB->id, $item->canal_id);
    }

    public function test_short_feed_nao_vaza_short_de_outro_canal(): void
    {
        $shortA = Content::factory()->create([
            'type' => 'short', 'video_ref' => 'guid-a', 'title' => 'Short do A',
            'canal_id' => $this->defaultCanal->id,
        ]);
        $shortB = Content::factory()->create([
            'type' => 'short', 'video_ref' => 'guid-b', 'title' => 'Short do B',
            'canal_id' => $this->canalB->id,
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $ids = collect($response->json('data'))->pluck('id');
        $this->assertContains($shortA->uuid, $ids->all());
        $this->assertNotContains($shortB->uuid, $ids->all());
    }

    public function test_short_show_de_outro_canal_retorna_404_idor(): void
    {
        $shortB = Content::factory()->create(['type' => 'short', 'canal_id' => $this->canalB->id]);

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$shortB->uuid}")
            ->assertStatus(404);

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$shortB->uuid}", ['X-Canal' => $this->canalB->uuid])
            ->assertStatus(200);
    }

    public function test_short_like_de_outro_canal_retorna_404_idor(): void
    {
        // Auditoria #1 — mesma classe de bug do route-model-binding em
        // Content, corrigida em ShortsController::resolveShort(). Prova a
        // correção pra shorts especificamente (só tinha teste pra Content
        // detail/playback antes desta rodada).
        $shortB = Content::factory()->create(['type' => 'short', 'canal_id' => $this->canalB->id]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$shortB->uuid}/like")
            ->assertStatus(404);
    }

    public function test_short_view_de_outro_canal_retorna_404_idor(): void
    {
        $shortB = Content::factory()->create(['type' => 'short', 'canal_id' => $this->canalB->id]);

        $this->actingAs($this->user)
            ->postJson("/api/shorts/{$shortB->uuid}/view")
            ->assertStatus(404);
    }

    public function test_short_comments_index_de_outro_canal_retorna_404_idor(): void
    {
        $shortB = Content::factory()->create(['type' => 'short', 'canal_id' => $this->canalB->id]);

        $this->actingAs($this->user)
            ->getJson("/api/shorts/{$shortB->uuid}/comments")
            ->assertStatus(404);
    }

    /**
     * Gap fechado na auditoria de multi-tenancy (2026-08-06): ShortComment
     * ganhou canal_id/BelongsToCanal (denormalizado do content pai, mesmo
     * padrão de Season/Episode) — ver
     * tests/Feature/Api/Shorts/ShortCommentCanalScopingTest.php pra cobertura
     * dedicada. Mantido aqui, ao lado dos outros IDOR de shorts, só trocando
     * a asserção de 200 pra 404 conforme a nota original deste teste já
     * instruía.
     */
    public function test_like_de_comentario_de_short_de_outro_canal_retorna_404_idor(): void
    {
        $shortB = Content::factory()->create(['type' => 'short', 'canal_id' => $this->canalB->id]);

        // canal_id não é mass-assignable — atribuído por fora antes do
        // save(), senão herdaria o CanalContext ambiente do teste (o canal
        // default), divergindo do canal do content pai.
        $comment = new ShortComment([
            'content_id' => $shortB->id,
            'user_id' => $this->user->id,
            'body' => 'comentário no canal B',
        ]);
        $comment->canal_id = $this->canalB->id;
        $comment->save();

        $this->actingAs($this->user)
            ->postJson("/api/shorts/comments/{$comment->uuid}/like")
            ->assertStatus(404);
    }

    public function test_season_e_episode_herdam_canal_id_do_conteudo_pai(): void
    {
        // Season/Episode só são criados via admin (sem CanalContext) —
        // canal_id vem por herança explícita do pai, atribuída no controller
        // antes do save() (ver AdminSeasonController/AdminEpisodeController
        // ::store). Testa via HTTP de verdade — o caminho real de produção —
        // com o conteúdo pai propositalmente em um canal DIFERENTE do canal
        // ambiente do teste, pra provar que a herança não vem do contexto.
        $admin = User::factory()->admin()->create();
        $series = Content::factory()->series()->create(['canal_id' => $this->canalB->id]);

        $seasonResponse = $this->actingAs($admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons", [
                'number' => 1,
                'title' => 'Temporada 1',
                'release_year' => 2026,
            ])
            ->assertStatus(201);

        // withoutGlobalScope(CanalScope) na leitura de verificação: a season
        // criada pertence ao canal B, mas o contexto ambiente do teste é o
        // canal A (default) — sem isso o próprio CanalScope filtraria o
        // registro que acabamos de provar existir via canal_id correto.
        $seasonUuid = $seasonResponse->json('data.id');
        $season = Season::withoutGlobalScope(CanalScope::class)->where('uuid', $seasonUuid)->firstOrFail();
        $this->assertSame($this->canalB->id, $season->canal_id);

        $episodeResponse = $this->actingAs($admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$seasonUuid}/episodes", [
                'number' => 1,
                'title' => 'Episódio 1',
                'duration_minutes' => 40,
            ])
            ->assertStatus(201);

        $episodeUuid = $episodeResponse->json('data.id');
        $episode = Episode::withoutGlobalScope(CanalScope::class)->where('uuid', $episodeUuid)->firstOrFail();
        $this->assertSame($this->canalB->id, $episode->canal_id);
    }
}
