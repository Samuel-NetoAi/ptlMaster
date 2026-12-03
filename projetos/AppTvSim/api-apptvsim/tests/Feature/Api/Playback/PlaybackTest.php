<?php

namespace Tests\Feature\Api\Playback;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Http;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class PlaybackTest extends TestCase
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
     * container — mesmo padrão de AdminVideoLibraryTest::bindPlayerTvSim(),
     * necessário porque VideoServiceProvider::register() já resolveu a
     * classe concreta no boot, antes do teste rodar.
     */
    private function bindPlayerTvSim(): void
    {
        $provider = new PlayerTvSimVideoProvider(
            new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true),
        );

        $this->app->bind(VideoPlaybackProvider::class, fn () => $provider);
    }

    public function test_retorna_url_de_playback_para_conteudo_simples(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $content = Content::factory()->movie()->create(['video_ref' => 'video-123']);

        $response = $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url", ['quality' => '720p']);

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => ['stream_url', 'expires_at', 'drm_token', 'subtitles'],
            ]);
    }

    public function test_retorna_url_de_playback_para_episodio(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $content = Content::factory()->series()->create();
        $season = Season::factory()->for($content)->create();
        $episode = Episode::factory()->for($season)->create([
            'video_ref' => 'episode-456',
        ]);

        $response = $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/episodes/{$episode->uuid}/url");

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => ['stream_url', 'expires_at'],
            ]);
    }

    public function test_episodio_de_outro_conteudo_retorna_404(): void
    {
        $content = Content::factory()->series()->create();
        $otherContent = Content::factory()->series()->create();
        $otherSeason = Season::factory()->for($otherContent)->create();
        $episode = Episode::factory()->for($otherSeason)->create();

        $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/episodes/{$episode->uuid}/url")
            ->assertStatus(404);
    }

    public function test_sem_autenticacao_retorna_401(): void
    {
        $content = Content::factory()->movie()->create(['video_ref' => 'video-123']);

        $this->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_resolucao_de_playback_tem_throttle_ativo(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $content = Content::factory()->movie()->create(['video_ref' => 'video-123']);

        $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(200)
            ->assertHeader('X-RateLimit-Limit');
    }

    public function test_resolucao_de_playback_bloqueia_colheita_em_massa(): void
    {
        // Sem teto, uma conta válida percorre o catálogo resolvendo a URL
        // assinada de cada uuid em loop, e cada miss de cache ainda dispara
        // uma requisição ao Player TV Sim.
        $this->fakePlayerTvSimPlaybackDefaults();
        $content = Content::factory()->movie()->create(['video_ref' => 'video-123']);

        for ($i = 0; $i < 30; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/playback/{$content->uuid}/url")
                ->assertStatus(200);
        }

        $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_playback_de_filme_e_de_episodio_dividem_o_mesmo_limite(): void
    {
        // Balde único entre as duas rotas: senão o colhedor alternaria entre
        // elas pra dobrar o teto por minuto.
        $this->fakePlayerTvSimPlaybackDefaults();
        $movie = Content::factory()->movie()->create(['video_ref' => 'video-123']);
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create(['video_ref' => 'episode-456']);

        for ($i = 0; $i < 30; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/playback/{$movie->uuid}/url")
                ->assertStatus(200);
        }

        $this->actingAs($this->user)
            ->postJson("/api/playback/{$series->uuid}/episodes/{$episode->uuid}/url")
            ->assertStatus(429);
    }

    public function test_limite_de_playback_e_por_usuario(): void
    {
        // Chave por usuário, não por IP: uma conta colhendo em massa não pode
        // derrubar o playback de terceiros (em teste todos compartilham
        // 127.0.0.1, então chavear por IP reprovaria aqui).
        $this->fakePlayerTvSimPlaybackDefaults();
        $content = Content::factory()->movie()->create(['video_ref' => 'video-123']);
        $outro = User::factory()->create();

        for ($i = 0; $i < 30; $i++) {
            $this->actingAs($this->user)
                ->postJson("/api/playback/{$content->uuid}/url")
                ->assertStatus(200);
        }
        $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(429);

        $this->actingAs($outro)
            ->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(200);
    }

    public function test_stream_url_reflete_a_url_assinada_devolvida_pelo_player_tvsim(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/guid-abc123/playback-token' => Http::response([
                'urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/guid-abc123/master.m3u8?token=xyz&expires=123'],
            ], 200),
        ]);

        $content = Content::factory()->movie()->create(['video_ref' => 'guid-abc123']);

        $response = $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url");

        $response->assertStatus(200);
        $this->assertSame(
            'https://player.tvsimbrasil.com.br/hls/guid-abc123/master.m3u8?token=xyz&expires=123',
            $response->json('data.stream_url'),
        );
    }

    public function test_provider_indisponivel_retorna_503_sem_video_substituto(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/guid-unavailable/playback-token' => Http::response([], 500),
        ]);

        $content = Content::factory()->movie()->create(['video_ref' => 'guid-unavailable']);

        $response = $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url");

        $response->assertStatus(503)->assertJsonPath('error.code', 'PLAYBACK_UNAVAILABLE');
        $this->assertNull($response->json('data.stream_url'));
    }

    public function test_expires_at_esta_no_futuro_e_coincide_com_ttl(): void
    {
        $this->fakePlayerTvSimPlaybackDefaults();
        $ttlMinutes = 45;
        // A validade informada segue o TTL real do token do Player, não o
        // valor genérico de playback (que só vale para demo/provider legado).
        Config::set('player_tvsim.playback_token_ttl_seconds', $ttlMinutes * 60);
        Config::set('playback.signed_url_ttl_minutes', 999);

        $content = Content::factory()->movie()->create(['video_ref' => 'guid-ttl']);

        $response = $this->actingAs($this->user)
            ->postJson("/api/playback/{$content->uuid}/url");

        $response->assertStatus(200);

        $expiresAt = CarbonImmutable::parse($response->json('data.expires_at'));
        $this->assertTrue($expiresAt->isFuture());
        $this->assertEqualsWithDelta(
            $ttlMinutes * 60,
            CarbonImmutable::now()->diffInSeconds($expiresAt),
            delta: 5,
        );
    }

    public function test_missing_movie_media_is_unavailable(): void
    {
        $this->bindPlayerTvSim();
        config(['playback.allow_demo_fallback' => false]);
        $content = Content::factory()->movie()->create(['video_ref' => null]);
        $this->actingAs($this->user)->postJson("/api/playback/{$content->uuid}/url")
            ->assertStatus(503)->assertJsonPath('error.code', 'PLAYBACK_UNAVAILABLE');
        Http::assertNothingSent();
    }

    public function test_missing_episode_media_does_not_play_parent_video(): void
    {
        $this->bindPlayerTvSim();
        config(['playback.allow_demo_fallback' => false]);
        $content = Content::factory()->series()->create(['video_ref' => 'parent-video']);
        $season = Season::factory()->for($content)->create();
        $episode = Episode::factory()->for($season)->create(['video_ref' => null]);
        $this->actingAs($this->user)->postJson("/api/playback/{$content->uuid}/episodes/{$episode->uuid}/url")
            ->assertStatus(503)->assertJsonPath('error.code', 'PLAYBACK_UNAVAILABLE');
        Http::assertNothingSent();
    }
}
