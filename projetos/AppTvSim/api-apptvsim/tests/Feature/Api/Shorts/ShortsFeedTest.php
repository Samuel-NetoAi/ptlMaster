<?php

namespace Tests\Feature\Api\Shorts;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Content;
use App\Models\ShortComment;
use App\Models\User;
use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class ShortsFeedTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
        Cache::flush();
    }

    /**
     * Rebinda VideoPlaybackProvider pro TV Sim Player diretamente no
     * container — mesmo padrão de PlaybackTest/AdminVideoLibraryTest.
     */
    private function bindPlayerTvSim(): void
    {
        $provider = new PlayerTvSimVideoProvider(
            new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true),
        );

        $this->app->bind(VideoPlaybackProvider::class, fn () => $provider);
    }

    public function test_feed_retorna_apenas_shorts(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        Content::factory()->count(4)->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short',
        ]);
        Content::factory()->count(2)->movie()->create();
        Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-draft-short',
            'is_published' => false,
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    '*' => [
                        'id',
                        'title',
                        'video_url',
                        'thumbnail_url',
                        'duration_seconds',
                        'likes_count',
                        'views_count',
                        'user_liked',
                        'related_content',
                    ],
                ],
                'meta' => ['next_cursor', 'has_more'],
            ]);

        $this->assertCount(4, $response->json('data'));
    }

    public function test_feed_traz_conteudo_relacionado_quando_vinculado(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $filme = Content::factory()->movie()->create(['title' => 'Longa Relacionado']);
        Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short-related-feed',
            'related_content_id' => $filme->id,
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200)
            ->assertJsonPath('data.0.related_content.id', $filme->uuid)
            ->assertJsonPath('data.0.related_content.title', 'Longa Relacionado');
    }

    public function test_feed_respeita_per_page_e_paginacao_por_cursor(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        Content::factory()->count(12)->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short',
        ]);

        $firstPage = $this->actingAs($this->user)->getJson('/api/shorts/feed?per_page=5');
        $firstPage->assertStatus(200);
        $this->assertCount(5, $firstPage->json('data'));
        $this->assertTrue($firstPage->json('meta.has_more'));
        $this->assertNotNull($firstPage->json('meta.next_cursor'));

        $nextCursor = $firstPage->json('meta.next_cursor');
        $secondPage = $this->actingAs($this->user)->getJson("/api/shorts/feed?per_page=5&cursor={$nextCursor}");
        $secondPage->assertStatus(200);

        $ids1 = collect($firstPage->json('data'))->pluck('id');
        $ids2 = collect($secondPage->json('data'))->pluck('id');
        $this->assertEmpty($ids1->intersect($ids2));
    }

    public function test_cursor_nao_duplica_itens_quando_novo_short_e_inserido_entre_paginas(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        // Um novo post no início do feed não pode duplicar itens entre páginas.
        collect(range(1, 5))->each(
            fn ($i) => Content::factory()->create([
                'type' => 'short',
                'video_ref' => "guid-{$i}",
                'duration_minutes' => 1,
                'feed_order' => $i * 10,
            ])
        );

        $firstPage = $this->actingAs($this->user)->getJson('/api/shorts/feed?per_page=3');
        $firstPage->assertStatus(200);
        $firstIds = collect($firstPage->json('data'))->pluck('id');
        $cursor = $firstPage->json('meta.next_cursor');

        Content::factory()->create([
            'type' => 'short',
            'video_ref' => 'guid-novo',
            'duration_minutes' => 1,
            'feed_order' => 5,
        ]);

        $secondPage = $this->actingAs($this->user)->getJson("/api/shorts/feed?per_page=3&cursor={$cursor}");
        $secondPage->assertStatus(200);
        $secondIds = collect($secondPage->json('data'))->pluck('id');

        $this->assertTrue($firstIds->intersect($secondIds)->isEmpty());
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->getJson('/api/shorts/feed')
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_video_url_reflete_a_url_assinada_devolvida_pelo_player_tvsim(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/guid-shorts-001/playback-token' => Http::response([
                'urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/guid-shorts-001/master.m3u8?token=xyz'],
            ], 200),
        ]);

        Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-shorts-001', 'duration_minutes' => 1]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200);
        $this->assertSame(
            'https://player.tvsimbrasil.com.br/hls/guid-shorts-001/master.m3u8?token=xyz',
            $response->json('data.0.video_url'),
        );
    }

    public function test_feed_ignora_short_sem_video_ref(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        Content::factory()->create(['type' => 'short', 'video_ref' => null, 'duration_minutes' => 1]);
        $realShort = Content::factory()->create([
            'type' => 'short',
            'video_ref' => 'guid-real-short',
            'duration_minutes' => 1,
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200);
        $this->assertCount(1, $response->json('data'));
        $this->assertSame($realShort->uuid, $response->json('data.0.id'));
    }

    public function test_limit_e_per_page_sao_equivalentes(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        Content::factory()->count(8)->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short',
        ]);

        $viaLimit = $this->actingAs($this->user)->getJson('/api/shorts/feed?limit=3');
        $viaPerPage = $this->actingAs($this->user)->getJson('/api/shorts/feed?per_page=3');

        $viaLimit->assertStatus(200);
        $viaPerPage->assertStatus(200);
        $this->assertCount(3, $viaLimit->json('data'));
        $this->assertCount(3, $viaPerPage->json('data'));
    }

    public function test_feed_prioriza_data_de_postagem_e_desempata_por_id(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $terceiro = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-3', 'duration_minutes' => 1, 'feed_order' => 10, 'created_at' => now()->subDays(2)]);
        $primeiro = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-1', 'duration_minutes' => 1, 'feed_order' => 30, 'created_at' => now()]);
        $segundo = Content::factory()->create(['type' => 'short', 'video_ref' => 'guid-2', 'duration_minutes' => 1, 'feed_order' => 20, 'created_at' => now()]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertSame([$segundo->uuid, $primeiro->uuid, $terceiro->uuid], $ids);
    }

    public function test_views_count_e_zero(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200)
            ->assertJsonPath('data.0.views_count', 0);
    }

    public function test_feed_reflete_comments_count_real(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-short-comments',
        ]);
        ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário 1',
        ]);
        $reply = ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'body' => 'Comentário 2',
        ]);
        ShortComment::query()->create([
            'content_id' => $short->id,
            'user_id' => $this->user->id,
            'parent_id' => $reply->id,
            'body' => 'Resposta ao comentário 2',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/shorts/feed');

        $response->assertStatus(200)
            ->assertJsonPath('data.0.comments_count', 3);
    }
}
