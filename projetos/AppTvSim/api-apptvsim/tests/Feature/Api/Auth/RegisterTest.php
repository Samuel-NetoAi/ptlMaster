<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RegisterTest extends TestCase
{
    use RefreshDatabase;

    private array $valid = [
        'name' => 'Filipe Santos',
        'email' => 'filipe@exemplo.com',
        'password' => 'Senha@123!',
        'password_confirmation' => 'Senha@123!',
    ];

    public function test_cadastro_retorna_tokens_e_dados_do_usuario(): void
    {
        $response = $this->postJson('/api/auth/register', $this->valid);

        $response->assertStatus(201)
            ->assertJsonStructure([
                'data' => [
                    'access_token',
                    'refresh_token',
                    'token_type',
                    'expires_in',
                    'expires_at',
                    'user' => ['id', 'name', 'email', 'avatar_url', 'subscription_status'],
                ],
            ])
            ->assertJsonPath('data.token_type', 'Bearer')
            ->assertJsonPath('data.user.email', 'filipe@exemplo.com')
            ->assertJsonPath('data.user.subscription_status', 'inactive');
    }

    public function test_uuid_e_retornado_como_id_do_usuario(): void
    {
        $response = $this->postJson('/api/auth/register', $this->valid);

        $userId = $response->json('data.user.id');
        $this->assertMatchesRegularExpression(
            '/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/',
            $userId
        );
    }

    public function test_usuario_e_persistido_no_banco(): void
    {
        $this->postJson('/api/auth/register', $this->valid);

        $this->assertDatabaseHas('users', ['email' => 'filipe@exemplo.com']);
    }

    public function test_email_duplicado_retorna_422(): void
    {
        User::factory()->create(['email' => 'filipe@exemplo.com']);

        $response = $this->postJson('/api/auth/register', $this->valid);

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR')
            ->assertJsonStructure(['error' => ['code', 'message', 'details']]);
    }

    public function test_senha_fraca_retorna_422(): void
    {
        $response = $this->postJson('/api/auth/register', array_merge($this->valid, [
            'password' => 'senha123',
            'password_confirmation' => 'senha123',
        ]));

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_confirmacao_de_senha_divergente_retorna_422(): void
    {
        $response = $this->postJson('/api/auth/register', array_merge($this->valid, [
            'password_confirmation' => 'SenhaErrada@1',
        ]));

        $response->assertStatus(422);
    }

    public function test_campos_obrigatorios_ausentes_retornam_422(): void
    {
        $response = $this->postJson('/api/auth/register', []);

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }
}
