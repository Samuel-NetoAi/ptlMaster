<?php

namespace Tests\Feature\PlayerTvSim;

use App\Contracts\Video\VideoInfo;
use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use App\Services\Video\PlaybackUnavailableException;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class PlayerTvSimVideoProviderTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        // 'array' em phpunit.xml não isola cache entre testes do mesmo
        // processo — evita um videoRef de um teste vazar cache para outro.
        Cache::flush();
    }

    private function provider(): PlayerTvSimVideoProvider
    {
        $client = new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true);

        return new PlayerTvSimVideoProvider($client);
    }

    public function test_missing_video_ref_is_unavailable_by_default(): void
    {
        config(['playback.allow_demo_fallback' => false]);
        $this->expectException(PlaybackUnavailableException::class);
        $this->provider()->resolvePlaybackUrl(null, 'movie');
    }

    public function test_explicit_demo_is_allowed_only_in_local_or_testing_with_url(): void
    {
        config(['playback.allow_demo_fallback' => true, 'playback.fallback_urls.auto' => 'https://demo.test/master.m3u8']);
        $this->assertSame('https://demo.test/master.m3u8', $this->provider()->resolvePlaybackUrl(null, 'movie'));
        $this->app->instance('env', 'production');
        $this->expectException(PlaybackUnavailableException::class);
        $this->provider()->resolvePlaybackUrl(null, 'movie');
    }

    public function test_demo_without_explicit_url_is_unavailable(): void
    {
        config(['playback.allow_demo_fallback' => true, 'playback.fallback_urls.auto' => '']);
        $this->expectException(PlaybackUnavailableException::class);
        $this->provider()->resolvePlaybackUrl('', 'movie');
    }

    public function test_resolve_playback_url_mints_token_and_caches_result(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/v1/playback-token' => Http::response([
                'urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/v1/master.m3u8?token=abc'],
            ], 200),
        ]);

        $provider = $this->provider();
        $first = $provider->resolvePlaybackUrl('v1', 'movie');
        $second = $provider->resolvePlaybackUrl('v1', 'movie');

        $this->assertSame('https://player.tvsimbrasil.com.br/hls/v1/master.m3u8?token=abc', $first);
        $this->assertSame($first, $second);
        Http::assertSentCount(1);
    }

    public function test_resolve_playback_url_requests_configured_ttl(): void
    {
        Http::fake([
            '*' => Http::response(['urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/v2/master.m3u8?token=x']], 200),
        ]);

        $this->provider()->resolvePlaybackUrl('v2', 'movie');

        Http::assertSent(function (Request $request) {
            return $request['expiresIn'] === (int) config('player_tvsim.playback_token_ttl_seconds');
        });
    }

    public function test_explicit_quality_selects_signed_variant_and_auto_keeps_master(): void
    {
        $master = 'https://player.tvsimbrasil.com.br/hls/quality/master.m3u8?token=test';
        Http::fake([
            '*/api/videos/quality/playback-token' => Http::response(['urls' => ['hls' => $master]]),
            $master => Http::response("#EXTM3U\n#EXT-X-STREAM-INF:RESOLUTION=1920x1080\n1080p/index.m3u8\n#EXT-X-STREAM-INF:RESOLUTION=1280x720\n720p/index.m3u8\n#EXT-X-STREAM-INF:RESOLUTION=854x480\n480p/index.m3u8\n"),
        ]);
        $provider = $this->provider();
        $this->assertSame($master, $provider->resolvePlaybackUrl('quality', 'series', 'auto'));
        Http::assertSentCount(1);
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/quality/720p/index.m3u8?token=test', $provider->resolvePlaybackUrl('quality', 'series', '720p'));
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/quality/1080p/index.m3u8?token=test', $provider->resolvePlaybackUrl('quality', 'series', '1080p'));
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/quality/480p/index.m3u8?token=test', $provider->resolvePlaybackUrl('quality', 'series', '360p'));
        Http::assertSentCount(2);
    }

    public function test_explicit_quality_uses_short_side_for_vertical_video(): void
    {
        $master = 'https://player.tvsimbrasil.com.br/hls/vertical/master.m3u8?token=test';
        Http::fake([
            '*/api/videos/vertical/playback-token' => Http::response(['urls' => ['hls' => $master]]),
            $master => Http::response("#EXTM3U\n#EXT-X-STREAM-INF:RESOLUTION=1080x1920\n1080p/index.m3u8\n#EXT-X-STREAM-INF:RESOLUTION=720x1280\n720p/index.m3u8\n#EXT-X-STREAM-INF:RESOLUTION=480x854\n480p/index.m3u8\n"),
        ]);
        $provider = $this->provider();
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/vertical/1080p/index.m3u8?token=test', $provider->resolvePlaybackUrl('vertical', 'movie', '1080p'));
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/vertical/720p/index.m3u8?token=test', $provider->resolvePlaybackUrl('vertical', 'movie', '720p'));
        $this->assertSame('https://player.tvsimbrasil.com.br/hls/vertical/480p/index.m3u8?token=test', $provider->resolvePlaybackUrl('vertical', 'movie', '480p'));
    }

    public function test_quality_manifest_failure_keeps_working_master(): void
    {
        $master = 'https://player.tvsimbrasil.com.br/hls/failure/master.m3u8?token=test';
        Http::fake([
            '*/api/videos/failure/playback-token' => Http::response(['urls' => ['hls' => $master]]),
            $master => Http::response('Unavailable', 503),
        ]);
        $this->assertSame($master, $this->provider()->resolvePlaybackUrl('failure', 'series', '1080p'));
    }

    public function test_real_video_failure_is_unavailable_even_when_demo_enabled(): void
    {
        Http::fake([
            '*' => Http::response(['error' => 'unavailable'], 500),
        ]);

        config(['playback.allow_demo_fallback' => true, 'playback.fallback_urls.auto' => 'https://demo.test/master.m3u8']);
        $this->expectException(PlaybackUnavailableException::class);
        $this->provider()->resolvePlaybackUrl('v3', 'movie');
    }

    public function test_resolve_preview_url_reuses_signed_playback_url(): void
    {
        Http::fake([
            '*' => Http::response(['urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/v4/master.m3u8?token=y']], 200),
        ]);

        $preview = $this->provider()->resolvePreviewUrl('v4', 'short');

        $this->assertSame('https://player.tvsimbrasil.com.br/hls/v4/master.m3u8?token=y', $preview);
    }

    public function test_resolve_preview_url_is_null_without_video_ref(): void
    {
        $this->assertNull($this->provider()->resolvePreviewUrl(null, 'short'));
    }

    public function test_get_video_info_maps_provider_fields(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/v5' => Http::response([
                'id' => 'v5',
                'status' => 'ready',
                'width' => 1920,
                'height' => 1080,
                'duration' => 132.4,
            ], 200),
        ]);

        $info = $this->provider()->getVideoInfo('v5');

        $this->assertInstanceOf(VideoInfo::class, $info);
        $this->assertSame(1920, $info->width);
        $this->assertSame(1080, $info->height);
        $this->assertSame(132.4, $info->durationSeconds);
        $this->assertSame('ready', $info->status);
    }

    public function test_get_video_info_is_null_without_video_ref(): void
    {
        $this->assertNull($this->provider()->getVideoInfo(null));
    }

    // ── VideoLibraryProvider (organização de vídeo no admin — ver
    // .specs/admin-apptvsim-video-provider-impacto.md §3) ──

    public function test_list_videos_maps_all_status_buckets_and_unknown_falls_back_to_error(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 5,
                'items' => [
                    ['id' => 'a', 'title' => 'A', 'status' => 'queued'],
                    ['id' => 'b', 'title' => 'B', 'status' => 'processing'],
                    ['id' => 'c', 'title' => 'C', 'status' => 'ready'],
                    ['id' => 'd', 'title' => 'D', 'status' => 'error'],
                    ['id' => 'e', 'title' => 'E', 'status' => 'algo-nao-mapeado'],
                ],
            ], 200),
        ]);

        $result = $this->provider()->listVideos(null, 20, 0);

        $this->assertSame(5, $result['total']);
        $statuses = array_map(fn ($item) => $item->status, $result['items']);
        $this->assertSame(['queued', 'processing', 'ready', 'error', 'error'], $statuses);
    }

    public function test_list_videos_maps_poster_from_urls_and_tolerates_missing_fields(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [[
                    'id' => 'v9', 'title' => 'Sem metadata completa', 'status' => 'ready',
                    'urls' => ['poster' => 'https://player.tvsimbrasil.com.br/poster/v9.jpg'],
                ]],
            ], 200),
        ]);

        $item = $this->provider()->listVideos(null, 20, 0)['items'][0];

        $this->assertSame('v9', $item->id);
        $this->assertSame('https://player.tvsimbrasil.com.br/poster/v9.jpg', $item->posterUrl);
        $this->assertNull($item->durationSeconds);
        $this->assertNull($item->width);
        $this->assertNull($item->height);
        $this->assertNull($item->createdAt);
    }

    public function test_list_videos_forwards_query_limit_and_offset(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response(['total' => 0, 'items' => []], 200),
        ]);

        $this->provider()->listVideos('busca', 15, 30);

        Http::assertSent(function (Request $request) {
            return str_contains($request->url(), 'q=busca')
                && str_contains($request->url(), 'limit=15')
                && str_contains($request->url(), 'offset=30');
        });
    }
}
