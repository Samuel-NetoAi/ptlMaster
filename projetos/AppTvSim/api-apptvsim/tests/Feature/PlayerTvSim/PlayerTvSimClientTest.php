<?php

namespace Tests\Feature\PlayerTvSim;

use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimException;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Tests\TestCase;

class PlayerTvSimClientTest extends TestCase
{
    private function client(): PlayerTvSimClient
    {
        return new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true);
    }

    public function test_get_video_returns_decoded_body(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/v1' => Http::response([
                'id' => 'v1',
                'status' => 'ready',
                'width' => 1920,
                'height' => 1080,
                'duration' => 132.4,
            ], 200),
        ]);

        $data = $this->client()->getVideo('v1');

        $this->assertSame('ready', $data['status']);
        $this->assertSame(1920, $data['width']);
        Http::assertSent(function (Request $request) {
            return $request->method() === 'GET'
                && $request->hasHeader('X-Api-Key', 'test-key')
                && str_ends_with($request->url(), '/api/videos/v1');
        });
    }

    public function test_get_video_throws_on_http_error(): void
    {
        Http::fake([
            '*' => Http::response(['error' => 'not found'], 404),
        ]);

        $this->expectException(PlayerTvSimException::class);

        $this->client()->getVideo('missing');
    }

    public function test_mint_playback_token_posts_expires_in_and_returns_urls(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/v1/playback-token' => Http::response([
                'id' => 'v1',
                'token' => 'abc.def',
                'expiresAt' => 1789012345,
                'urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/v1/master.m3u8?token=abc.def'],
            ], 200),
        ]);

        $result = $this->client()->mintPlaybackToken('v1', 7200);

        $this->assertSame('https://player.tvsimbrasil.com.br/hls/v1/master.m3u8?token=abc.def', $result['urls']['hls']);
        Http::assertSent(function (Request $request) {
            return $request->method() === 'POST'
                && str_ends_with($request->url(), '/api/videos/v1/playback-token')
                && $request['expiresIn'] === 7200;
        });
    }

    public function test_mint_playback_token_throws_on_http_error(): void
    {
        Http::fake([
            '*' => Http::response(['error' => 'forbidden'], 403),
        ]);

        $this->expectException(PlayerTvSimException::class);

        $this->client()->mintPlaybackToken('v1', 7200);
    }

    public function test_list_videos_sends_query_limit_and_offset_and_returns_items(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [['id' => 'v1', 'title' => 'Ep 1', 'status' => 'ready']],
            ], 200),
        ]);

        $result = $this->client()->listVideos('piloto', 20, 40);

        $this->assertSame(1, $result['total']);
        $this->assertSame('v1', $result['items'][0]['id']);
        Http::assertSent(function (Request $request) {
            return $request->method() === 'GET'
                && str_contains($request->url(), '/api/videos?')
                && str_contains($request->url(), 'q=piloto')
                && str_contains($request->url(), 'limit=20')
                && str_contains($request->url(), 'offset=40');
        });
    }

    public function test_list_videos_omits_query_param_when_null(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response(['total' => 0, 'items' => []], 200),
        ]);

        $this->client()->listVideos(null, 20, 0);

        Http::assertSent(fn (Request $request) => ! str_contains($request->url(), 'q='));
    }

    public function test_list_videos_throws_on_http_error(): void
    {
        // 4xx, não 5xx — evita disparar o retry real de client() (com sleep)
        // e deixar o teste lento por causa de uma falha que não é transitória.
        Http::fake([
            '*' => Http::response(['error' => 'bad request'], 400),
        ]);

        $this->expectException(PlayerTvSimException::class);

        $this->client()->listVideos(null, 20, 0);
    }

    public function test_upstream_error_body_and_signed_url_are_not_written_to_logs(): void
    {
        Http::fake(['*' => Http::response(['url' => 'https://media.test/a?token=SECRET_SENTINEL'], 403)]);
        Log::spy();
        try {
            $this->client()->mintPlaybackToken('v1', 7200);
            $this->fail('Expected upstream failure.');
        } catch (PlayerTvSimException) {
            Log::shouldHaveReceived('error')->once()->withArgs(function ($message, $context) {
                $this->assertStringNotContainsString('SECRET_SENTINEL', json_encode([$message, $context]));
                $this->assertSame(403, $context['status']);
                $this->assertArrayHasKey('exception_type', $context);
                $this->assertArrayNotHasKey('exception', $context);

                return true;
            });
        }
    }
}
