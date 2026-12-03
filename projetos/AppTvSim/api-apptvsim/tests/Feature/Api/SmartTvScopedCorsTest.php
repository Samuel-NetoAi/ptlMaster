<?php

namespace Tests\Feature\Api;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class SmartTvScopedCorsTest extends TestCase
{
    use RefreshDatabase;

    private function enableOtt(): void
    {
        config(['smart_tv.allowed_origins' => ['http://127.0.0.1:5174', 'null'],
            'cors.allowed_origins' => ['http://localhost:3000', 'http://127.0.0.1:3000']]);
    }

    private function preflight(string $path, string $method = 'GET', string $origin = 'null')
    {
        return $this->call('OPTIONS', $path, server: [
            'HTTP_ORIGIN' => $origin,
            'HTTP_ACCESS_CONTROL_REQUEST_METHOD' => $method,
            'HTTP_ACCESS_CONTROL_REQUEST_HEADERS' => 'authorization,content-type,x-canal,x-profile',
        ]);
    }

    public function test_opt_in_allows_ott_paths_without_cookies_and_preserves_admin_boundary(): void
    {
        $this->enableOtt();
        foreach (['null', 'http://127.0.0.1:5174'] as $origin) {
            foreach ([['/api/user/profiles', 'GET'], ['/api/catalog', 'GET'], ['/api/catalog/category/curadoria', 'GET'], ['/api/auth/login', 'POST'], ['/api/auth/refresh', 'POST'], ['/api/playback/uuid/episodes/episode/url', 'POST'], ['/api/progress/uuid', 'PUT']] as [$path, $method]) {
                $response = $this->preflight($path, $method, $origin)->assertSuccessful();
                $this->assertSame($origin, $response->headers->get('Access-Control-Allow-Origin'));
                $this->assertNull($response->headers->get('Access-Control-Allow-Credentials'));
                $this->assertStringContainsString('origin', strtolower($response->headers->get('Vary')));
            }
            foreach (['/api/admin/users', '/api/user/profile', '/api/user/profiles/uuid', '/api/catalog/anything/private', '/sanctum/csrf-cookie'] as $path) {
                $this->assertNotSame($origin, $this->preflight($path, 'GET', $origin)->headers->get('Access-Control-Allow-Origin'));
            }
        }
        $this->assertSame('http://localhost:3000', $this->preflight('/api/admin/users', 'GET', 'http://localhost:3000')->headers->get('Access-Control-Allow-Origin'));
        $this->assertNotSame('https://untrusted.example', $this->preflight('/api/catalog', 'GET', 'https://untrusted.example')->headers->get('Access-Control-Allow-Origin'));
    }

    public function test_opaque_origin_is_denied_by_default(): void
    {
        config(['smart_tv.allowed_origins' => [], 'cors.allowed_origins' => ['http://localhost:3000']]);
        $this->assertNotSame('null', $this->preflight('/api/catalog')->headers->get('Access-Control-Allow-Origin'));
    }

    public function test_missing_invalid_token_and_cookie_cannot_read_private_ott_data(): void
    {
        $this->enableOtt();
        foreach ([['Origin' => 'null'], ['Origin' => 'null', 'Authorization' => 'Bearer invalid'], ['Origin' => 'null', 'Cookie' => 'session=fake']] as $headers) {
            $response = $this->getJson('/api/user/profiles', $headers)->assertUnauthorized();
            $this->assertSame('null', $response->headers->get('Access-Control-Allow-Origin'));
            $this->assertNull($response->headers->get('Access-Control-Allow-Credentials'));
            $this->assertFalse($response->headers->has('Set-Cookie'));
        }
    }

    public function test_real_bearer_can_read_own_profiles_and_retry_header_is_exposed(): void
    {
        $this->enableOtt();
        $user = User::factory()->create();
        $token = $user->createToken('ott-scope-test', ['access'])->plainTextToken;
        $response = $this->getJson('/api/user/profiles', ['Origin' => 'null', 'Authorization' => 'Bearer '.$token])->assertOk();
        $this->assertSame('null', $response->headers->get('Access-Control-Allow-Origin'));
        $this->assertStringContainsString('retry-after', strtolower($response->headers->get('Access-Control-Expose-Headers')));
        $this->assertNotEmpty($response->json('data'));
        $this->getJson('/api/user/profiles', ['Origin' => 'null', 'Authorization' => 'Bearer '.$token, 'Cookie' => 'anything=1'])->assertUnauthorized();
    }
}
