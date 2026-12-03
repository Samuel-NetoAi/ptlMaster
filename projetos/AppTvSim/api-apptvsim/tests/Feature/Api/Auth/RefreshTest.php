<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RefreshTest extends TestCase
{
    use RefreshDatabase;

    public function test_refresh_valido_retorna_novo_access_token(): void
    {
        $user = User::factory()->create();
        $refresh = $user->createToken('refresh:default', ['*'], Carbon::now()->addDays(30));

        $response = $this->postJson('/api/auth/refresh', [
            'refresh_token' => $refresh->plainTextToken,
        ]);

        $response->assertOk()
            ->assertJsonStructure([
                'data' => ['access_token', 'token_type', 'expires_in', 'expires_at'],
            ])
            ->assertJsonPath('data.token_type', 'Bearer');
    }

    public function test_refresh_sem_token_retorna_401(): void
    {
        $this->postJson('/api/auth/refresh', [])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_refresh_com_token_invalido_retorna_401(): void
    {
        $this->postJson('/api/auth/refresh', ['refresh_token' => 'token-falso'])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_refresh_com_access_token_em_vez_de_refresh_retorna_401(): void
    {
        $user = User::factory()->create();
        $access = $user->createToken('access', ['*'], Carbon::now()->addHour());

        $this->postJson('/api/auth/refresh', ['refresh_token' => $access->plainTextToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_refresh_expirado_retorna_401(): void
    {
        $user = User::factory()->create();
        $refresh = $user->createToken('refresh:default', ['*'], Carbon::now()->subMinute());

        $this->postJson('/api/auth/refresh', ['refresh_token' => $refresh->plainTextToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_refresh_revoga_access_tokens_anteriores_do_mesmo_dispositivo(): void
    {
        $user = User::factory()->create();
        $user->createToken('access:default', ['*'], Carbon::now()->addHour());
        $user->createToken('access:default', ['*'], Carbon::now()->addHour());
        $refresh = $user->createToken('refresh:default', ['*'], Carbon::now()->addDays(30));

        $this->postJson('/api/auth/refresh', ['refresh_token' => $refresh->plainTextToken])
            ->assertOk();

        $this->assertSame(1, $user->tokens()->where('name', 'access:default')->count());
    }

    public function test_refresh_nao_revoga_access_token_de_outro_dispositivo(): void
    {
        $user = User::factory()->create();
        $accessTablet = $user->createToken('access:tablet', ['*'], Carbon::now()->addHour())->plainTextToken;
        $refreshPhone = $user->createToken('refresh:phone', ['*'], Carbon::now()->addDays(30));

        $this->postJson('/api/auth/refresh', ['refresh_token' => $refreshPhone->plainTextToken])
            ->assertOk();

        $this->withToken($accessTablet)->getJson('/api/auth/me')->assertStatus(200);
    }
}
