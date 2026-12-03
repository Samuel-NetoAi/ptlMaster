<?php

namespace Tests\Feature\Api\Playback;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Content;
use App\Models\User;
use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Sleep;
use Tests\TestCase;

/**
 * Validade efetiva da URL de reprodução (D-13/D-20 em .specs/colab):
 * `expires_at` acompanha a emissão do token, inclusive quando a URL vem do
 * cache, e `refresh: true` emite URL nova com trava, cooldown e limite.
 */
class PlaybackExpiryTest extends TestCase
{
    use RefreshDatabase;

    private const TTL = 7200;

    private const MARGIN = 300;

    private User $user;

    private int $mints = 0;

    private bool $playerFails = false;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
        Config::set('player_tvsim.playback_token_ttl_seconds', self::TTL);
        Config::set('player_tvsim.playback_token_refresh_margin_seconds', self::MARGIN);
        $this->user = User::factory()->create();
        $this->app->bind(VideoPlaybackProvider::class, fn () => new PlayerTvSimVideoProvider(
            new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true),
        ));
        $this->travelTo(CarbonImmutable::parse('2026-11-25 12:00:00'));
    }

    /** Cada emissão devolve uma URL distinta (token-1, token-2…). */
    private function fakePlayer(array $extra = [], int $status = 200): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*/playback-token' => function () use ($extra, $status) {
                if ($this->playerFails) {
                    return Http::response([], 500);
                }
                $this->mints++;

                return Http::response(array_merge([
                    'urls' => ['hls' => "https://player.tvsimbrasil.com.br/hls/v/master.m3u8?token={$this->mints}"],
                ], $extra), $status);
            },
        ]);
    }

    private function play(Content $content, array $body = [])
    {
        return $this->actingAs($this->user)->postJson("/api/playback/{$content->uuid}/url", $body);
    }

    public function test_url_do_cache_informa_a_validade_da_emissao_e_nao_agora_mais_ttl(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-aged']);
        $mintedAt = CarbonImmutable::now();

        $first = $this->play($content)->assertOk();
        $this->assertSame($mintedAt->addSeconds(self::TTL)->toIso8601String(), $first->json('data.expires_at'));

        // 100 min depois: ainda servida do cache, com a MESMA validade.
        $this->travel(6000)->seconds();
        $aged = $this->play($content)->assertOk();

        $this->assertSame(1, $this->mints);
        $this->assertSame($first->json('data.stream_url'), $aged->json('data.stream_url'));
        $this->assertSame($mintedAt->addSeconds(self::TTL)->toIso8601String(), $aged->json('data.expires_at'));
    }

    public function test_dentro_da_margem_emite_url_nova_com_validade_nova(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-margin']);
        $this->play($content)->assertOk();

        $this->travel(self::TTL - self::MARGIN + 1)->seconds();
        $renewed = $this->play($content)->assertOk();

        $this->assertSame(2, $this->mints);
        $this->assertStringEndsWith('token=2', $renewed->json('data.stream_url'));
        $this->assertSame(CarbonImmutable::now()->addSeconds(self::TTL)->toIso8601String(), $renewed->json('data.expires_at'));
    }

    public function test_expires_at_do_player_mais_curto_e_plausivel_encurta_a_validade(): void
    {
        $reported = CarbonImmutable::now()->addSeconds(3600)->getTimestamp();
        $this->fakePlayer(['expiresAt' => $reported]);
        $content = Content::factory()->movie()->create(['video_ref' => 'v-reported']);

        $response = $this->play($content)->assertOk();

        $this->assertSame(CarbonImmutable::createFromTimestamp($reported)->toIso8601String(), $response->json('data.expires_at'));
    }

    public function test_expires_at_do_player_em_milissegundos_tambem_e_aceito(): void
    {
        $reported = CarbonImmutable::now()->addSeconds(1800)->getTimestamp();
        $this->fakePlayer(['expiresAt' => $reported * 1000]);
        $content = Content::factory()->movie()->create(['video_ref' => 'v-ms']);

        $response = $this->play($content)->assertOk();

        $this->assertSame(CarbonImmutable::createFromTimestamp($reported)->toIso8601String(), $response->json('data.expires_at'));
    }

    public function test_expires_at_do_player_implausivel_e_ignorado(): void
    {
        // Além do TTL pedido: não pode alongar a validade calculada.
        $this->fakePlayer(['expiresAt' => CarbonImmutable::now()->addDays(3)->getTimestamp()]);
        $content = Content::factory()->movie()->create(['video_ref' => 'v-implausible']);

        $response = $this->play($content)->assertOk();

        $this->assertSame(CarbonImmutable::now()->addSeconds(self::TTL)->toIso8601String(), $response->json('data.expires_at'));
    }

    public function test_ttl_menor_que_a_margem_nao_quebra_e_nao_guarda_cache(): void
    {
        Config::set('player_tvsim.playback_token_ttl_seconds', 120);
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-short']);

        $this->play($content)->assertOk()
            ->assertJsonPath('data.expires_at', CarbonImmutable::now()->addSeconds(120)->toIso8601String());
        $this->play($content)->assertOk();

        $this->assertSame(2, $this->mints);
    }

    public function test_refresh_emite_url_nova_e_substitui_o_cache(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-refresh']);
        $this->play($content)->assertOk();

        $this->travel(60)->seconds();
        $refreshed = $this->play($content, ['refresh' => true])->assertOk();
        $after = $this->play($content)->assertOk();

        $this->assertSame(2, $this->mints);
        $this->assertStringEndsWith('token=2', $refreshed->json('data.stream_url'));
        $this->assertSame(CarbonImmutable::now()->addSeconds(self::TTL)->toIso8601String(), $refreshed->json('data.expires_at'));
        $this->assertSame($refreshed->json('data.stream_url'), $after->json('data.stream_url'));
    }

    public function test_refresh_depois_de_outra_renovacao_ja_concluida_emite_de_novo(): void
    {
        // Ex.: o Player foi reiniciado e invalidou a emissão recente; o cliente
        // vê 403 e pede outra. Reaproveitar a emissão anterior devolveria a URL ruim.
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-sequencial']);
        $this->play($content)->assertOk();

        $this->travel(60)->seconds();
        $this->play($content, ['refresh' => true])->assertOk();
        $this->travel(10)->seconds();
        $second = $this->play($content, ['refresh' => true])->assertOk();

        $this->assertSame(3, $this->mints);
        $this->assertStringEndsWith('token=3', $second->json('data.stream_url'));
    }

    public function test_refresh_que_esperava_o_lock_reaproveita_a_emissao_feita_depois_que_ele_chegou(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-fila']);
        $this->play($content)->assertOk();
        // Simula outra renovação que terminou ENQUANTO este pedido esperava o lock:
        // a entrada no cache foi gravada depois do instante de chegada deste pedido.
        $entry = Cache::get('player_tvsim:playback:v2:v-fila');
        $entry['url'] = 'https://player.tvsimbrasil.com.br/hls/v/master.m3u8?token=da-outra-renovacao';
        $entry['stored_at'] = (float) CarbonImmutable::now()->addSeconds(5)->format('U.u');
        Cache::put('player_tvsim:playback:v2:v-fila', $entry, 3600);

        $response = $this->play($content, ['refresh' => true])->assertOk();

        $this->assertSame(1, $this->mints, 'não emitiu de novo');
        $this->assertStringEndsWith('token=da-outra-renovacao', $response->json('data.stream_url'));
    }

    public function test_falha_no_refresh_retorna_503_e_preserva_o_cache_valido(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-refresh-fail']);
        $original = $this->play($content)->assertOk()->json('data.stream_url');

        $this->travel(60)->seconds();
        $this->playerFails = true;
        $this->play($content, ['refresh' => true])
            ->assertStatus(503)->assertJsonPath('error.code', 'PLAYBACK_UNAVAILABLE');

        $this->assertSame($original, $this->play($content)->assertOk()->json('data.stream_url'));
    }

    public function test_limite_de_refresh_por_usuario_e_video_retorna_429_sem_chamar_o_player(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-limit']);

        for ($i = 0; $i < 3; $i++) {
            $this->travel(31)->seconds();
            $this->play($content, ['refresh' => true])->assertOk();
        }
        $mintsBefore = $this->mints;

        $this->travel(31)->seconds();
        $limited = $this->play($content, ['refresh' => true]);

        $limited->assertStatus(429);
        $this->assertNotNull($limited->headers->get('Retry-After'));
        $this->assertSame($mintsBefore, $this->mints);
    }

    public function test_emissao_normal_respeita_o_lock_de_outra_emissao_do_mesmo_video(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-locked']);
        // Outra requisição (ou renovação forçada) está emitindo este vídeo.
        $held = Cache::lock('player_tvsim:playback:v2:lock:v-locked', 40);
        $this->assertTrue($held->get());
        // A espera do lock mede o tempo por Carbon; com o relógio congelado do
        // teste ela nunca terminaria. Cada "sono" falso avança o relógio.
        Sleep::fake(syncWithCarbon: true);

        $this->play($content)->assertStatus(503)->assertJsonPath('error.code', 'PLAYBACK_UNAVAILABLE');
        $this->assertSame(0, $this->mints);

        // Liberado o lock, a próxima requisição emite normalmente.
        $held->release();
        $this->play($content)->assertOk();
        $this->assertSame(1, $this->mints);
    }

    public function test_refresh_invalido_e_recusado(): void
    {
        $this->fakePlayer();
        $content = Content::factory()->movie()->create(['video_ref' => 'v-invalid']);

        $this->play($content, ['refresh' => 'talvez'])->assertStatus(422);
        $this->assertSame(0, $this->mints);
    }
}
