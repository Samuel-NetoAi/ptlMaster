<?php

namespace Tests\Feature\Api\Auth;

use App\Models\PasswordResetCode;
use App\Models\User;
use App\Notifications\PasswordResetCodeNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class ForgotPasswordTest extends TestCase
{
    use RefreshDatabase;

    public function test_retorna_200_e_envia_codigo_para_email_cadastrado(): void
    {
        Notification::fake();

        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);

        $this->postJson('/api/auth/forgot-password', ['email' => 'usuario@exemplo.com'])
            ->assertOk()
            ->assertJsonStructure(['data' => ['message']]);

        Notification::assertSentTo($user, PasswordResetCodeNotification::class);
        $this->assertDatabaseHas('password_reset_codes', ['email' => 'usuario@exemplo.com']);
    }

    public function test_retorna_200_sem_enviar_nada_para_email_nao_cadastrado(): void
    {
        Notification::fake();

        $this->postJson('/api/auth/forgot-password', ['email' => 'naoexiste@exemplo.com'])
            ->assertOk()
            ->assertJsonStructure(['data' => ['message']]);

        Notification::assertNothingSent();
        $this->assertDatabaseMissing('password_reset_codes', ['email' => 'naoexiste@exemplo.com']);
    }

    public function test_pedido_repetido_dentro_da_janela_de_throttle_nao_gera_novo_codigo(): void
    {
        Notification::fake();

        $user = User::factory()->create(['email' => 'usuario@exemplo.com']);

        $this->postJson('/api/auth/forgot-password', ['email' => 'usuario@exemplo.com'])->assertOk();
        $firstHash = PasswordResetCode::find('usuario@exemplo.com')->code_hash;

        $this->postJson('/api/auth/forgot-password', ['email' => 'usuario@exemplo.com'])->assertOk();

        $this->assertSame($firstHash, PasswordResetCode::find('usuario@exemplo.com')->code_hash);
        Notification::assertSentToTimes($user, PasswordResetCodeNotification::class, 1);
    }

    public function test_email_invalido_retorna_422(): void
    {
        $this->postJson('/api/auth/forgot-password', ['email' => 'nao-e-email'])
            ->assertStatus(422);
    }

    public function test_email_ausente_retorna_422(): void
    {
        $this->postJson('/api/auth/forgot-password', [])
            ->assertStatus(422);
    }
}
