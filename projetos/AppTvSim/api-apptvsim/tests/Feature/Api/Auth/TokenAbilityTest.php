<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Garante a separação de abilities entre access e refresh tokens:
 * um refresh token não pode autenticar em rotas protegidas (#1 da auditoria).
 */
class TokenAbilityTest extends TestCase
{
    use RefreshDatabase;

    public function test_access_token_acessa_rota_protegida(): void
    {
        $user = User::factory()->create();
        $access = $user->createToken('access', ['*'], Carbon::now()->addHour());

        $this->withToken($access->plainTextToken)
            ->getJson('/api/auth/me')
            ->assertStatus(200);
    }

    public function test_refresh_token_nao_acessa_rota_protegida(): void
    {
        $user = User::factory()->create();
        $refresh = $user->createToken('refresh', ['refresh'], Carbon::now()->addDays(30));

        // Token é válido, mas não tem a ability 'access' exigida pela rota.
        $this->withToken($refresh->plainTextToken)
            ->getJson('/api/auth/me')
            ->assertStatus(403);
    }

    public function test_refresh_token_nao_acessa_recurso_do_app(): void
    {
        $user = User::factory()->create();
        $refresh = $user->createToken('refresh', ['refresh'], Carbon::now()->addDays(30));

        $this->withToken($refresh->plainTextToken)
            ->getJson('/api/watchlist')
            ->assertStatus(403);
    }
}
