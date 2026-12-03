<?php

namespace Tests\Feature\Api\Auth;

use App\Models\PasswordResetCode;
use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class ResetPasswordTest extends TestCase
{
    use RefreshDatabase;

    private function requestCodeFor(User $user): string
    {
        Notification::fake();

        $this->postJson('/api/auth/forgot-password', ['email' => $user->email])->assertOk();

        $code = null;
        Notification::assertSentTo($user, PasswordResetCodeNotification::class, function ($notification) use (&$code) {
            $code = $notification->code;

            return true;
        });

        return $code;
    }

    public function test_reset_com_codigo_correto_troca_a_senha_e_derruba_sessoes(): void
    {
        $user = User::factory()->create(['email' => 'usuario@exemplo.com', 'password' => Hash::make('SenhaAntiga@123')]);
        $token = $user->createToken('access:default')->plainTextToken;
        $code = $this->requestCodeFor($user);

        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => $code,
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertOk()->assertJsonStructure(['data' => ['message']]);

        $this->assertTrue(Hash::check('SenhaNova@123', $user->fresh()->password));
        $this->assertDatabaseMissing('password_reset_codes', ['email' => 'usuario@exemplo.com']);
        $this->assertDatabaseCount('personal_access_tokens', 0);

        $this->postJson('/api/auth/login', ['email' => 'usuario@exemplo.com', 'password' => 'SenhaNova@123'])
            ->assertOk();
    }

    public function test_reset_com_codigo_errado_incrementa_tentativas_e_retorna_422(): void
    {
        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);
        $this->requestCodeFor($user);

        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => '000000',
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertStatus(422);

        $this->assertSame(1, PasswordResetCode::find('usuario@exemplo.com')->attempts);
    }

    public function test_codigo_e_invalidado_apos_exceder_tentativas(): void
    {
        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);
        $code = $this->requestCodeFor($user);

        for ($i = 0; $i < 5; $i++) {
            $this->postJson('/api/auth/reset-password', [
                'email' => 'usuario@exemplo.com',
                'code' => '000000',
                'password' => 'SenhaNova@123',
                'password_confirmation' => 'SenhaNova@123',
            ])->assertStatus(422);
        }

        // Mesmo o código correto não funciona mais — passou do limite de tentativas.
        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => $code,
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertStatus(422);

        $this->assertDatabaseMissing('password_reset_codes', ['email' => 'usuario@exemplo.com']);
    }

    public function test_reset_com_codigo_expirado_retorna_422(): void
    {
        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);
        $code = $this->requestCodeFor($user);

        PasswordResetCode::where('email', 'usuario@exemplo.com')->update([
            'expires_at' => now()->subMinute(),
        ]);

        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => $code,
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertStatus(422);
    }

    public function test_reset_sem_pedido_previo_retorna_422(): void
    {
        User::factory()->create(['email' => 'usuario@exemplo.com']);

        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => '123456',
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertStatus(422);
    }

    public function test_codigo_com_formato_invalido_retorna_422(): void
    {
        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => 'abcdef',
            'password' => 'SenhaNova@123',
            'password_confirmation' => 'SenhaNova@123',
        ])->assertStatus(422);
    }

    public function test_senha_fraca_retorna_422(): void
    {
        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);
        $code = $this->requestCodeFor($user);

        $this->postJson('/api/auth/reset-password', [
            'email' => 'usuario@exemplo.com',
            'code' => $code,
            'password' => '12345678',
            'password_confirmation' => '12345678',
        ])->assertStatus(422);
    }
}
