<?php

namespace Tests\Feature\Api\Auth;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\PersonalAccessToken;
use Tests\TestCase;

class LoginTest extends TestCase
{
    use RefreshDatabase;

    public function test_login_com_credenciais_validas_retorna_tokens(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $response = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
        ]);

        $response->assertStatus(200)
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
            ->assertJsonPath('data.user.email', $user->email);
    }

    public function test_login_com_senha_errada_retorna_401(): void
    {
        $user = User::factory()->create();

        $response = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ]);

        $response->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_usuario_pode_corrigir_a_senha_apos_uma_tentativa_errada(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ])->assertStatus(401);

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
        ])->assertStatus(200);
    }

    public function test_logins_corretos_nao_consumem_o_limite_de_senhas_invalidas(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);
        $payload = [
            'email' => $user->email,
            'password' => 'Senha@123!',
            'device_name' => 'teste-limite-sucesso',
        ];

        for ($attempt = 1; $attempt <= 12; $attempt++) {
            $this->postJson('/api/auth/login', $payload)->assertOk();
        }
    }

    public function test_formularios_invalidos_nao_consumem_o_limite_de_senhas_invalidas(): void
    {
        $user = User::factory()->create();

        for ($attempt = 1; $attempt <= 12; $attempt++) {
            $this->postJson('/api/auth/login', [
                'email' => $user->email,
            ])->assertStatus(422);
        }

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ])->assertStatus(401);
    }

    public function test_login_permite_dez_tentativas_por_conta_e_ip(): void
    {
        $user = User::factory()->create();
        $payload = [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ];

        for ($attempt = 1; $attempt <= 10; $attempt++) {
            $this->postJson('/api/auth/login', $payload)->assertStatus(401);
        }

        $this->postJson('/api/auth/login', $payload)
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_contas_diferentes_no_mesmo_ip_nao_compartilham_o_limite_curto(): void
    {
        $firstUser = User::factory()->create();
        $secondUser = User::factory()->create();

        for ($attempt = 1; $attempt <= 10; $attempt++) {
            $this->postJson('/api/auth/login', [
                'email' => $firstUser->email,
                'password' => 'SenhaErrada@1',
            ])->assertStatus(401);
        }

        $this->postJson('/api/auth/login', [
            'email' => $secondUser->email,
            'password' => 'SenhaErrada@1',
        ])->assertStatus(401);
    }

    public function test_login_limita_a_mesma_conta_mesmo_trocando_de_ip(): void
    {
        $user = User::factory()->create();
        $payload = [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ];

        // 2 tentativas por IP fica bem abaixo do teto de 10/min por conta+IP,
        // mas o teto cross-IP de 20/min por conta bloqueia mesmo assim.
        for ($attempt = 1; $attempt <= 20; $attempt++) {
            $this->withServerVariables(['REMOTE_ADDR' => "10.0.0.{$attempt}"])
                ->postJson('/api/auth/login', $payload)
                ->assertStatus(401);
        }

        $this->withServerVariables(['REMOTE_ADDR' => '10.0.0.21'])
            ->postJson('/api/auth/login', $payload)
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_login_nao_soma_limite_cross_ip_entre_contas_diferentes(): void
    {
        $firstUser = User::factory()->create();
        $secondUser = User::factory()->create();

        for ($attempt = 1; $attempt <= 20; $attempt++) {
            $this->withServerVariables(['REMOTE_ADDR' => "10.0.1.{$attempt}"])
                ->postJson('/api/auth/login', [
                    'email' => $firstUser->email,
                    'password' => 'SenhaErrada@1',
                ])->assertStatus(401);
        }

        $this->withServerVariables(['REMOTE_ADDR' => '10.0.1.21'])
            ->postJson('/api/auth/login', [
                'email' => $secondUser->email,
                'password' => 'SenhaErrada@1',
            ])->assertStatus(401);
    }

    public function test_login_com_email_inexistente_retorna_401(): void
    {
        $response = $this->postJson('/api/auth/login', [
            'email' => 'naoexiste@exemplo.com',
            'password' => 'Senha@123!',
        ]);

        $response->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_campos_obrigatorios_ausentes_retornam_422(): void
    {
        $response = $this->postJson('/api/auth/login', []);

        $response->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_login_nao_vaza_qual_campo_esta_errado(): void
    {
        $user = User::factory()->create();

        $wrongPassword = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'SenhaErrada@1',
        ]);

        $wrongEmail = $this->postJson('/api/auth/login', [
            'email' => 'errado@exemplo.com',
            'password' => 'Senha@123!',
        ]);

        // Ambos retornam 401 com a mesma estrutura — não vaza qual campo está errado
        $this->assertEquals(401, $wrongPassword->status());
        $this->assertEquals(401, $wrongEmail->status());
        $this->assertEquals($wrongPassword->json('error.code'), $wrongEmail->json('error.code'));
    }

    public function test_login_em_dispositivo_diferente_nao_revoga_sessao_existente(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $phone = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
            'device_name' => 'phone',
        ]);
        $phoneTokenId = PersonalAccessToken::findToken($phone->json('data.access_token'))->id;

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
            'device_name' => 'tablet',
        ])->assertStatus(200);

        // Sessão do phone continua íntegra no banco após login do tablet
        $this->assertDatabaseHas('personal_access_tokens', ['id' => $phoneTokenId]);
    }

    public function test_login_repetido_no_mesmo_dispositivo_revoga_sessao_anterior_desse_dispositivo(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $first = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
            'device_name' => 'phone',
        ]);
        $firstTokenId = PersonalAccessToken::findToken($first->json('data.access_token'))->id;

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
            'device_name' => 'phone',
        ])->assertStatus(200);

        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $firstTokenId]);
    }

    public function test_login_sem_device_name_mantem_comportamento_de_sessao_unica(): void
    {
        $user = User::factory()->create(['password' => bcrypt('Senha@123!')]);

        $first = $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
        ]);
        $firstTokenId = PersonalAccessToken::findToken($first->json('data.access_token'))->id;

        $this->postJson('/api/auth/login', [
            'email' => $user->email,
            'password' => 'Senha@123!',
        ])->assertStatus(200);

        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $firstTokenId]);
    }
}
