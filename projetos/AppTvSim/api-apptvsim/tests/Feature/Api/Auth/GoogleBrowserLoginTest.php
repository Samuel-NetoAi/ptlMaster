<?php

namespace Tests\Feature\Api\Auth;

use App\Models\GoogleBrowserTransaction;
use App\Models\User;
use App\Notifications\GoogleLinkCodeNotification;
use App\Support\GoogleBrowserTelemetry;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Factory;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Notification;
use Sentry\Event;
use Tests\Support\FakesSocialIdTokens;
use Tests\TestCase;

class GoogleBrowserLoginTest extends TestCase
{
    use FakesSocialIdTokens, RefreshDatabase;

    private string $verifier;

    protected function setUp(): void
    {
        parent::setUp();
        $this->verifier = str_repeat('v', 43);
        config(['google_browser.enabled' => true, 'google_browser.client_id' => 'browser-client', 'google_browser.client_secret' => 'test-secret']);
        config(['mail.default' => 'smtp']);
        Http::preventStrayRequests();
    }

    private function start(): array
    {
        $challenge = rtrim(strtr(base64_encode(hash('sha256', $this->verifier, true)), '+/', '-_'), '=');
        $data = $this->postJson('/api/auth/google/browser/start', ['code_challenge' => $challenge, 'device_name' => 'test-device'])->assertCreated()->json('data');
        $this->assertStringNotContainsString('test-secret', json_encode($data));

        return $data;
    }

    private function authorize(array $data, array $overrides = []): array
    {
        $response = $this->get($data['browser_url'])->assertRedirect();
        parse_str(parse_url($response->headers->get('Location'), PHP_URL_QUERY), $query);
        $corrupt = $overrides['_corrupt'] ?? false;
        unset($overrides['_corrupt']);
        $claims = array_merge([
            'iss' => 'https://accounts.google.com', 'aud' => 'browser-client', 'sub' => 'browser-google-sub',
            'nonce' => $query['nonce'], 'email' => 'browser@example.com', 'email_verified' => true,
            'name' => 'Browser User', 'exp' => now()->addHour()->timestamp,
        ], $overrides);
        Http::swap(new Factory);
        Http::preventStrayRequests();
        $this->fakeProviderJwks('https://www.googleapis.com/oauth2/v3/certs');
        $token = $this->signSocialIdToken($claims);
        if ($corrupt) {
            $parts = explode('.', $token);
            $parts[2][0] = $parts[2][0] === 'a' ? 'b' : 'a';
            $token = implode('.', $parts);
        }
        Http::fake(['https://oauth2.googleapis.com/token' => Http::response(['id_token' => $token])]);
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state'], 'code' => 'test-code']))->assertRedirect(route('google.browser.result'));

        return $query;
    }

    private function proof(array $data): array
    {
        return ['transaction_id' => $data['transaction_id'], 'code_verifier' => $this->verifier];
    }

    public function test_link_code_rejects_non_delivery_mailers_without_generating_a_code(): void
    {
        Notification::fake();
        User::factory()->create(['email' => 'browser@example.com', 'google_id' => null]);
        $data = $this->start();
        $this->authorize($data);
        foreach (['log', 'array', 'failover', 'missing'] as $mailer) {
            config(['mail.default' => $mailer]);
            $this->postJson('/api/auth/google/browser/link-code', $this->proof($data))
                ->assertStatus(503)->assertJsonPath('error.code', 'GOOGLE_LINK_MAIL_UNAVAILABLE');
            $tx = GoogleBrowserTransaction::findOrFail($data['transaction_id']);
            $this->assertNull($tx->link_code_hash);
            $this->assertNull($tx->link_code_sent_at);
        }
        Notification::assertNothingSent();
    }

    public function test_creates_session_once_and_erases_identity(): void
    {
        $data = $this->start();
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(202);
        $this->authorize($data);
        $this->assertStringNotContainsString('browser@example.com', DB::table('google_browser_transactions')->value('identity'));
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertCreated()->assertJsonPath('data.user.email', 'browser@example.com')->assertJsonStructure(['data' => ['access_token', 'refresh_token']]);
        $this->assertNull(GoogleBrowserTransaction::find($data['transaction_id'])->identity);
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409);
    }

    public function test_opening_google_and_returning_to_app_does_not_authenticate(): void
    {
        $data = $this->start();
        $this->get($data['browser_url'])->assertRedirect();
        // These pages are navigation only, even if visited before Google confirms.
        $this->get('/auth/google/result')->assertOk();
        $this->get('/auth/google/complete')->assertOk();
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))
            ->assertStatus(202)->assertJsonPath('data.status', 'pending')
            ->assertJsonMissingPath('data.access_token');
        $this->assertDatabaseCount('users', 0);
        $this->assertDatabaseCount('personal_access_tokens', 0);
        Http::assertNothingSent();
    }

    public function test_callback_without_google_code_cannot_authenticate(): void
    {
        $data = $this->start();
        $response = $this->get($data['browser_url'])->assertRedirect();
        parse_str(parse_url($response->headers->get('Location'), PHP_URL_QUERY), $query);
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state']]))
            ->assertRedirect(route('google.browser.result'));
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409);
        $this->assertDatabaseCount('users', 0);
        $this->assertDatabaseCount('personal_access_tokens', 0);
        Http::assertNothingSent();
    }

    public function test_success_layout_requires_a_verified_google_callback(): void
    {
        $data = $this->start();
        $this->authorize($data);
        $this->get('/auth/google/result')->assertOk()
            ->assertSee('Google confirmado!')->assertSee('Identidade confirmada');
        $this->get('/auth/google/result')->assertOk()->assertDontSee('Google confirmado!');
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_ticket_state_and_browser_session_are_required(): void
    {
        $data = $this->start();
        $response = $this->get($data['browser_url'])->assertRedirect();
        parse_str(parse_url($response->headers->get('Location'), PHP_URL_QUERY), $query);
        $this->get($data['browser_url'])->assertStatus(400);
        $this->get('/auth/google/callback?state=wrong&code=ignored')->assertStatus(400);
        $this->flushSession();
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state'], 'code' => 'ignored']))->assertStatus(400);
        Http::assertNothingSent();
    }

    public function test_wrong_proof_expiry_and_cancellation(): void
    {
        $data = $this->start();
        $this->postJson('/api/auth/google/browser/complete', array_merge($this->proof($data), ['code_verifier' => str_repeat('x', 43)]))->assertStatus(400);
        $this->postJson('/api/auth/google/browser/cancel', $this->proof($data))->assertOk();
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409)->assertJsonPath('error.code', 'GOOGLE_FLOW_CANCELLED');
        $data = $this->start();
        $this->travel(6)->minutes();
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(410);
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_denied_consent(): void
    {
        $data = $this->start();
        $response = $this->get($data['browser_url']);
        parse_str(parse_url($response->headers->get('Location'), PHP_URL_QUERY), $query);
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state'], 'error' => 'access_denied']))->assertRedirect();
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409);
        Http::assertNothingSent();
    }

    public function test_invalid_claims_are_rejected(): void
    {
        foreach ([['nonce' => 'wrong'], ['aud' => 'wrong'], ['exp' => now()->subHour()->timestamp], ['iss' => 'wrong'], ['sub' => ''], ['email_verified' => false], ['exp' => null], ['_corrupt' => true]] as $claims) {
            $data = $this->start();
            $this->authorize($data, $claims);
            $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409);
        }
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_email_link_requires_code_and_preserves_account(): void
    {
        Notification::fake();
        $user = User::factory()->create(['email' => 'browser@example.com']);
        $data = $this->start();
        $this->authorize($data);
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409)->assertJsonPath('error.code', 'GOOGLE_LINK_REQUIRED');
        $this->assertNull($user->fresh()->google_id);
        $this->postJson('/api/auth/google/browser/link-code', $this->proof($data))->assertOk();
        $code = null;
        Notification::assertSentTo($user, GoogleLinkCodeNotification::class, function ($notification) use (&$code) {
            $code = $notification->code;

            return true;
        });
        $this->postJson('/api/auth/google/browser/link-code', $this->proof($data))->assertStatus(429);
        $this->postJson('/api/auth/google/browser/complete', array_merge($this->proof($data), ['link_code' => '000000']))->assertStatus(422);
        $this->postJson('/api/auth/google/browser/complete', array_merge($this->proof($data), ['link_code' => $code]))->assertOk()->assertJsonPath('data.user.id', $user->uuid);
        $this->assertSame('browser-google-sub', $user->fresh()->google_id);
        $this->assertDatabaseCount('users', 1);
    }

    public function test_bound_and_banned_accounts(): void
    {
        $user = User::factory()->create(['email' => 'old@example.com']);
        $user->google_id = 'browser-google-sub';
        $user->save();
        $data = $this->start();
        $this->authorize($data);
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertOk()->assertJsonPath('data.user.id', $user->uuid);
        $user->is_banned = true;
        $user->save();
        $data = $this->start();
        $this->authorize($data);
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(403);
    }

    public function test_cannot_replace_an_existing_google_identity(): void
    {
        $user = User::factory()->create(['email' => 'browser@example.com']);
        $user->google_id = 'another-sub';
        $user->save();
        $data = $this->start();
        $this->authorize($data);
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409)->assertJsonPath('error.code', 'GOOGLE_LINK_CONFLICT');
        $this->assertSame('another-sub', $user->fresh()->google_id);
    }

    public function test_authenticated_account_can_confirm_its_own_link(): void
    {
        $user = User::factory()->create(['email' => 'browser@example.com']);
        $token = $user->createToken('access:existing', ['*'], now()->addHour())->plainTextToken;
        $data = $this->start();
        $this->authorize($data);
        $this->withToken($token)->postJson('/api/auth/google/browser/complete', $this->proof($data))
            ->assertOk()->assertJsonPath('data.user.id', $user->uuid);
        $this->assertSame('browser-google-sub', $user->fresh()->google_id);
    }

    public function test_five_wrong_codes_cannot_be_reset_by_resending(): void
    {
        Notification::fake();
        User::factory()->create(['email' => 'browser@example.com']);
        $data = $this->start();
        $this->authorize($data);
        $this->postJson('/api/auth/google/browser/link-code', $this->proof($data))->assertOk();
        for ($attempt = 0; $attempt < 5; $attempt++) {
            $this->postJson('/api/auth/google/browser/complete', array_merge($this->proof($data), ['link_code' => '000000']))->assertStatus(422);
        }
        $this->postJson('/api/auth/google/browser/link-code', $this->proof($data))->assertStatus(429);
        $this->postJson('/api/auth/google/browser/complete', array_merge($this->proof($data), ['link_code' => '000000']))->assertStatus(429);
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_callback_replay_cannot_exchange_another_code(): void
    {
        $data = $this->start();
        $query = $this->authorize($data);
        $count = count(Http::recorded());
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state'], 'code' => 'second-code']))->assertStatus(400);
        $this->assertCount($count, Http::recorded());
        $this->get('/auth/google/result')->assertOk()->assertDontSee('test-secret')->assertDontSee('test-code');
    }

    public function test_failed_exchange_has_no_identity_or_session_and_returns_no_credentials(): void
    {
        $data = $this->start();
        $response = $this->get($data['browser_url'])->assertRedirect();
        parse_str(parse_url($response->headers->get('Location'), PHP_URL_QUERY), $query);
        Http::fake(['https://oauth2.googleapis.com/token' => Http::response(['error' => 'invalid_grant', 'secret' => 'do-not-log'], 400)]);
        $this->get('/auth/google/callback?'.http_build_query(['state' => $query['state'], 'code' => 'private-code']))->assertRedirect(route('google.browser.result'));
        $this->assertNull(GoogleBrowserTransaction::find($data['transaction_id'])->identity);
        $this->get('/auth/google/result')->assertOk()->assertDontSee('private-code')->assertDontSee('do-not-log');
        $this->postJson('/api/auth/google/browser/complete', $this->proof($data))->assertStatus(409);
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_sensitive_flow_requests_are_not_exported_to_sentry(): void
    {
        $this->get('/auth/google/result')->assertOk();
        $event = Event::createEvent();
        $event->setRequest(['url' => 'https://example.test/auth/google/callback', 'query_string' => 'code=private-code']);
        $this->assertNull(GoogleBrowserTelemetry::event($event));
    }

    public function test_disabled_feature_has_no_side_effects(): void
    {
        config(['google_browser.enabled' => false]);
        $this->postJson('/api/auth/google/browser/start', ['code_challenge' => str_repeat('a', 43), 'device_name' => 'test'])->assertStatus(503);
        $this->assertDatabaseCount('google_browser_transactions', 0);
    }
}
