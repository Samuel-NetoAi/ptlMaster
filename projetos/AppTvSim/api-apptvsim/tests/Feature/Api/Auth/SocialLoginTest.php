<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Tests\Support\FakesSocialIdTokens;
use Tests\TestCase;

class SocialLoginTest extends TestCase
{
    use FakesSocialIdTokens;
    use RefreshDatabase;

    private const GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';

    private const APPLE_JWKS_URL = 'https://appleid.apple.com/auth/keys';

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'services.google.client_id' => 'test-google-client-id',
            'services.apple.bundle_id' => 'test-apple-bundle-id',
        ]);
    }

    public function test_login_social_cria_conta_nova_com_email_verificado(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-123',
            'email' => 'novo@exemplo.com',
            'email_verified' => true,
            'name' => 'Novo Usuário',
            'exp' => now()->addHour()->timestamp,
        ]);

        $response = $this->postJson('/api/auth/social/google', ['id_token' => $idToken]);

        $response->assertStatus(201)
            ->assertJsonPath('data.user.email', 'novo@exemplo.com')
            ->assertJsonPath('data.user.name', 'Novo Usuário');

        $user = User::where('email', 'novo@exemplo.com')->firstOrFail();
        $this->assertNull($user->password);
        $this->assertSame('google-sub-123', $user->google_id);
        $this->assertNotNull($user->email_verified_at);
    }

    public function test_login_social_recorrente_retorna_mesma_conta(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);
        $user = User::factory()->create(['google_id' => 'google-sub-456']);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-456',
            'email' => $user->email,
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $response = $this->postJson('/api/auth/social/google', ['id_token' => $idToken]);

        $response->assertStatus(200)->assertJsonPath('data.user.id', $user->uuid);
        $this->assertSame(1, User::where('google_id', 'google-sub-456')->count());
    }

    public function test_vincula_automaticamente_conta_existente_por_email_verificado(): void
    {
        $this->fakeProviderJwks(self::APPLE_JWKS_URL);
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://appleid.apple.com',
            'aud' => 'test-apple-bundle-id',
            'sub' => 'apple-sub-789',
            'email' => $user->email,
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $response = $this->postJson('/api/auth/social/apple', ['id_token' => $idToken]);

        // 200 (não 201) — vincula à conta existente, não cria outra.
        $response->assertStatus(200)->assertJsonPath('data.user.id', $user->uuid);
        $this->assertSame('apple-sub-789', $user->fresh()->apple_id);
        $this->assertSame(1, User::where('email', $user->email)->count());
    }

    public function test_email_nao_verificado_nao_vincula(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);
        $user = User::factory()->create();

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-000',
            'email' => $user->email,
            'email_verified' => false,
            'exp' => now()->addHour()->timestamp,
        ]);

        $response = $this->postJson('/api/auth/social/google', ['id_token' => $idToken]);

        $response->assertStatus(422)->assertJsonPath('error.code', 'SOCIAL_EMAIL_NOT_VERIFIED');
        $this->assertNull($user->fresh()->google_id);
    }

    public function test_email_verified_como_string_e_tratado_como_booleano(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-str',
            'email' => 'strverified@exemplo.com',
            'email_verified' => 'true',
            'exp' => now()->addHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])->assertStatus(201);
    }

    public function test_token_com_audience_errado_retorna_401(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'outro-client-id-qualquer',
            'sub' => 'google-sub-aud',
            'email' => 'aud@exemplo.com',
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'INVALID_SOCIAL_TOKEN');
    }

    public function test_token_expirado_retorna_401(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-exp',
            'email' => 'exp@exemplo.com',
            'email_verified' => true,
            'exp' => now()->subHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'INVALID_SOCIAL_TOKEN');
    }

    public function test_issuer_errado_retorna_401(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://forjado.exemplo.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-iss',
            'email' => 'iss@exemplo.com',
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'INVALID_SOCIAL_TOKEN');
    }

    public function test_usuario_banido_nao_recebe_tokens(): void
    {
        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);
        $user = User::factory()->create(['google_id' => 'google-sub-banned', 'is_banned' => true]);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-banned',
            'email' => $user->email,
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'BANNED');

        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_id_token_ausente_retorna_422(): void
    {
        $this->postJson('/api/auth/social/google', [])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_rotacao_de_kid_fora_do_cache_ainda_verifica_com_sucesso(): void
    {
        // Cache pré-existente com um kid diferente do usado pra assinar este
        // token — simula uma chave já cacheada de antes de uma rotação no
        // provider. O verifier precisa refazer o fetch e ainda assim validar.
        Cache::put('jwks:google', [
            'keys' => [[
                'kty' => 'RSA', 'use' => 'sig', 'alg' => 'RS256',
                'kid' => 'kid-antigo', 'n' => 'x', 'e' => 'AQAB',
            ]],
        ], 60 * 60 * 12);

        $this->fakeProviderJwks(self::GOOGLE_JWKS_URL);

        $idToken = $this->signSocialIdToken([
            'iss' => 'https://accounts.google.com',
            'aud' => 'test-google-client-id',
            'sub' => 'google-sub-rotate',
            'email' => 'rotate@exemplo.com',
            'email_verified' => true,
            'exp' => now()->addHour()->timestamp,
        ]);

        $this->postJson('/api/auth/social/google', ['id_token' => $idToken])->assertStatus(201);
    }

    public function test_conta_google_com_senha_propria_permite_login_tradicional(): void
    {
        $user = User::factory()->create([
            'google_id' => 'google-com-senha',
            'password' => bcrypt('SenhaLocal@Teste23'),
        ]);

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaLocal@Teste23',
        ])->assertOk()->assertJsonPath('data.user.id', $user->uuid);
    }

    public function test_login_tradicional_com_senha_nula_retorna_401_nao_500(): void
    {
        $user = User::factory()->create(['google_id' => 'google-sub-nopass']);
        DB::table('users')->where('id', $user->id)->update(['password' => null]);

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'QualquerSenha@1',
        ])->assertStatus(401)->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }
}
