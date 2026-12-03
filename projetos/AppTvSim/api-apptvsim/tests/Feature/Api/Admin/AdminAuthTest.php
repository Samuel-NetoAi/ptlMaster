<?php

namespace Tests\Feature\Api\Admin;

use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminAuthTest extends TestCase
{
    use RefreshDatabase;

    public function test_login_com_credenciais_admin_validas_retorna_tokens(): void
    {
        $admin = User::factory()->admin()->create(['password' => bcrypt('Senha@123!')]);

        $this->postJson('/api/admin/auth/login', [
            'email' => $admin->email,
            'password' => 'Senha@123!',
        ])->assertStatus(200)
            ->assertJsonStructure(['data' => ['access_token', 'refresh_token']]);
    }

    public function test_login_com_senha_errada_retorna_401(): void
    {
        $admin = User::factory()->admin()->create();

        $this->postJson('/api/admin/auth/login', [
            'email' => $admin->email,
            'password' => 'SenhaErrada@1',
        ])->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_login_de_usuario_nao_admin_com_senha_certa_nao_vaza_que_a_senha_esta_certa(): void
    {
        // #16 da auditoria: antes, senha certa de usuário não-admin retornava
        // 403 (diferente do 401 de senha errada) — oráculo de credential
        // stuffing. Agora ambos devem ser indistinguíveis.
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $withCorrectPassword = $this->postJson('/api/admin/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
        ]);

        $withWrongPassword = $this->postJson('/api/admin/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ]);

        $this->assertSame(401, $withCorrectPassword->status());
        $this->assertSame(401, $withWrongPassword->status());
        $this->assertSame(
            $withCorrectPassword->json('error.code'),
            $withWrongPassword->json('error.code'),
        );
    }

    public function test_login_de_admin_banido_retorna_403(): void
    {
        $admin = User::factory()->admin()->create([
            'password' => bcrypt('Senha@123!'),
            'is_banned' => true,
        ]);

        $this->postJson('/api/admin/auth/login', [
            'email' => $admin->email,
            'password' => 'Senha@123!',
        ])->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_sem_token_retorna_401(): void
    {
        $this->getJson('/api/admin/contents')->assertStatus(401);
    }

    public function test_usuario_nao_admin_retorna_403(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user)
            ->getJson('/api/admin/contents')
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_admin_acessa_listagem(): void
    {
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)
            ->getJson('/api/admin/contents')
            ->assertStatus(200)
            ->assertJsonStructure(['data', 'meta']);
    }

    public function test_admin_logout_revoga_access_e_refresh_token(): void
    {
        $admin = User::factory()->admin()->create();
        $access = $admin->createToken('admin_access')->plainTextToken;
        $refresh = $admin->createToken('admin_refresh', ['refresh'], Carbon::now()->addDays(30));

        $this->withToken($access)->postJson('/api/admin/auth/logout')
            ->assertStatus(204);

        $this->assertDatabaseMissing('personal_access_tokens', [
            'id' => $refresh->accessToken->id,
        ]);

        // O admin_refresh_token revogado não deve mais conseguir emitir um novo admin_access_token
        $this->postJson('/api/admin/auth/refresh', ['refresh_token' => $refresh->plainTextToken])
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_admin_logout_nao_afeta_tokens_de_sessao_regular(): void
    {
        $admin = User::factory()->admin()->create();
        $adminAccess = $admin->createToken('admin_access')->plainTextToken;
        $regularAccess = $admin->createToken('access', ['*'])->plainTextToken;

        $this->withToken($adminAccess)->postJson('/api/admin/auth/logout')
            ->assertStatus(204);

        // Sessão regular (Flutter) do mesmo usuário continua válida
        $this->withToken($regularAccess)->getJson('/api/auth/me')
            ->assertStatus(200);
    }
}
