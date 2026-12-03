<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class LogoutTest extends TestCase
{
    use RefreshDatabase;

    public function test_logout_retorna_204(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('access')->plainTextToken;

        $this->withToken($token)->postJson('/api/auth/logout')
            ->assertStatus(204);
    }

    public function test_logout_remove_token_do_banco(): void
    {
        $user = User::factory()->create();
        $result = $user->createToken('access');

        $this->withToken($result->plainTextToken)->postJson('/api/auth/logout')
            ->assertStatus(204);

        // Token deve ter sido removido da base de dados
        $this->assertDatabaseMissing('personal_access_tokens', [
            'id' => $result->accessToken->id,
        ]);
    }

    public function test_logout_sem_token_retorna_401(): void
    {
        $this->postJson('/api/auth/logout')
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_logout_invalida_apenas_token_atual_nao_todos(): void
    {
        $user = User::factory()->create();
        $tokenA = $user->createToken('access:phone')->plainTextToken;
        $tokenB = $user->createToken('access:tablet')->plainTextToken;

        $this->withToken($tokenA)->postJson('/api/auth/logout')
            ->assertStatus(204);

        // Token B do outro dispositivo ainda funciona
        $this->withToken($tokenB)->getJson('/api/auth/me')
            ->assertStatus(200);
    }

    public function test_logout_revoga_tambem_o_refresh_token(): void
    {
        $user = User::factory()->create();
        $access = $user->createToken('access:default')->plainTextToken;
        $refresh = $user->createToken('refresh:default', ['refresh'], Carbon::now()->addDays(30));

        $this->withToken($access)->postJson('/api/auth/logout')
            ->assertStatus(204);

        $this->assertDatabaseMissing('personal_access_tokens', [
            'id' => $refresh->accessToken->id,
        ]);

        // O refresh_token revogado não deve mais conseguir emitir um novo access_token
        $this->postJson('/api/auth/refresh', ['refresh_token' => $refresh->plainTextToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_logout_nao_revoga_refresh_token_de_outro_dispositivo(): void
    {
        $user = User::factory()->create();
        $accessPhone = $user->createToken('access:phone')->plainTextToken;
        $refreshPhone = $user->createToken('refresh:phone', ['refresh'], Carbon::now()->addDays(30));
        $refreshTablet = $user->createToken('refresh:tablet', ['refresh'], Carbon::now()->addDays(30));

        $this->withToken($accessPhone)->postJson('/api/auth/logout')
            ->assertStatus(204);

        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $refreshPhone->accessToken->id]);
        $this->assertDatabaseHas('personal_access_tokens', ['id' => $refreshTablet->accessToken->id]);
    }
}
