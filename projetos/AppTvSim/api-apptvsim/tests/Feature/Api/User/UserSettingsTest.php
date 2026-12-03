<?php

namespace Tests\Feature\Api\User;

use App\Models\User;
use Carbon\Carbon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class UserSettingsTest extends TestCase
{
    use RefreshDatabase;

    public function test_obtem_perfil_do_usuario(): void
    {
        $user = User::factory()->create([
            'preferred_language' => 'en-US',
            'default_quality' => '720p',
            'autoplay_enabled' => false,
        ]);

        $this->actingAs($user)
            ->getJson('/api/user/profile')
            ->assertOk()
            ->assertJsonPath('data.name', $user->name)
            ->assertJsonPath('data.preferred_language', 'en-US')
            ->assertJsonPath('data.default_quality', '720p')
            ->assertJsonPath('data.autoplay_enabled', false)
            ->assertJsonPath('data.is_admin', false)
            ->assertJsonPath('data.admin_role', null);
    }

    public function test_perfil_expoe_acesso_administrativo_definido_no_cadastro(): void
    {
        $admin = User::factory()->editor()->create();

        $this->actingAs($admin)
            ->getJson('/api/user/profile')
            ->assertOk()
            ->assertJsonPath('data.email', $admin->email)
            ->assertJsonPath('data.is_admin', true)
            ->assertJsonPath('data.admin_role', 'editor');
    }

    public function test_atualiza_nome_avatar_e_preferencias(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user)
            ->putJson('/api/user/profile', [
                'name' => 'Samuel Atualizado',
                'avatar_url' => 'asset:assets/images/Capas-01.png',
                'preferred_language' => 'es-ES',
                'default_quality' => '1080p',
                'autoplay_enabled' => false,
            ])
            ->assertOk()
            ->assertJsonPath('data.name', 'Samuel Atualizado')
            ->assertJsonPath('data.avatar_url', 'asset:assets/images/Capas-01.png')
            ->assertJsonPath('data.preferred_language', 'es-ES')
            ->assertJsonPath('data.default_quality', '1080p')
            ->assertJsonPath('data.autoplay_enabled', false);
    }

    public function test_troca_senha_com_sucesso(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('Senha@123!'),
        ]);

        $this->actingAs($user)
            ->putJson('/api/user/password', [
                'current_password' => 'Senha@123!',
                'password' => 'NovaSenha@123!',
                'password_confirmation' => 'NovaSenha@123!',
            ])
            ->assertNoContent();

        $this->assertTrue(Hash::check('NovaSenha@123!', $user->fresh()->password));
    }

    public function test_troca_senha_revoga_outras_sessoes_mas_mantem_a_atual(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('Senha@123!'),
        ]);

        $currentAccess = $user->createToken('access');
        $oldRefresh = $user->createToken('refresh', ['refresh'], Carbon::now()->addDays(30));

        $this->withToken($currentAccess->plainTextToken)
            ->putJson('/api/user/password', [
                'current_password' => 'Senha@123!',
                'password' => 'NovaSenha@123!',
                'password_confirmation' => 'NovaSenha@123!',
            ])
            ->assertNoContent();

        // O token usado nesta própria requisição continua válido
        $this->assertDatabaseHas('personal_access_tokens', [
            'id' => $currentAccess->accessToken->id,
        ]);

        // Qualquer outra sessão (ex.: refresh_token vazado) é revogada
        $this->assertDatabaseMissing('personal_access_tokens', [
            'id' => $oldRefresh->accessToken->id,
        ]);
    }

    public function test_rejeita_senha_atual_incorreta(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('Senha@123!'),
        ]);

        $this->actingAs($user)
            ->putJson('/api/user/password', [
                'current_password' => 'Errada@123!',
                'password' => 'NovaSenha@123!',
                'password_confirmation' => 'NovaSenha@123!',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_atualiza_avatar_por_endpoint_dedicado(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();
        $file = UploadedFile::fake()->image('selfie.jpg', 400, 400);

        $response = $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => $file]);

        $response->assertOk()->assertJsonStructure(['data' => ['avatar_url']]);

        $url = $response->json('data.avatar_url');
        $this->assertStringStartsWith("/storage/images/avatars/{$user->uuid}/", $url);
        Storage::disk('public')->assertExists(str_replace('/storage/', '', $url));
    }

    public function test_avatar_rejeita_arquivo_que_nao_e_imagem(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();
        $file = UploadedFile::fake()->create('script.php', 10, 'application/x-php');

        $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => $file])
            ->assertStatus(422);
    }

    public function test_avatar_rejeita_arquivo_acima_de_5mb(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();
        $file = UploadedFile::fake()->image('grande.jpg')->size(6000);

        $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => $file])
            ->assertStatus(422);
    }

    public function test_avatar_substitui_e_apaga_arquivo_anterior_do_proprio_usuario(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();

        $first = $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => UploadedFile::fake()->image('first.jpg')])
            ->json('data.avatar_url');

        $oldPath = str_replace('/storage/', '', $first);
        Storage::disk('public')->assertExists($oldPath);

        $second = $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => UploadedFile::fake()->image('second.jpg')])
            ->json('data.avatar_url');

        Storage::disk('public')->assertMissing($oldPath);
        Storage::disk('public')->assertExists(str_replace('/storage/', '', $second));
    }

    public function test_avatar_nao_apaga_arquivo_fora_da_propria_pasta_do_usuario(): void
    {
        Storage::fake('public');
        $user = User::factory()->create();

        // Simula avatar_url manipulado via PUT /user/profile apontando para
        // um arquivo público de outro recurso (ex.: thumbnail de conteúdo) —
        // o endpoint de upload nunca deve apagar algo fora da própria pasta.
        Storage::disk('public')->put('images/content/outro-uuid/poster.jpg', 'conteudo-alheio');
        $user->avatar_url = '/storage/images/content/outro-uuid/poster.jpg';
        $user->save();

        $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => UploadedFile::fake()->image('novo.jpg')])
            ->assertOk();

        Storage::disk('public')->assertExists('images/content/outro-uuid/poster.jpg');
    }

    public function test_remove_conta_com_sucesso(): void
    {
        $user = User::factory()->create([
            'name' => 'Samuel Original',
            'email' => 'samuel.original@exemplo.com',
            'password' => Hash::make('Senha@123!'),
        ]);
        $originalUuid = $user->uuid;

        $token = $user->createToken('access');

        $this->withToken($token->plainTextToken)
            ->deleteJson('/api/user/account', ['current_password' => 'Senha@123!'])
            ->assertNoContent();

        $fresh = User::find($user->id);
        $this->assertNotNull($fresh->account_deleted_at);
        $this->assertSame($originalUuid, $fresh->uuid);
        $this->assertNotSame('Samuel Original', $fresh->name);
        $this->assertNotSame('samuel.original@exemplo.com', $fresh->email);
        $this->assertNull($fresh->avatar_url);
        $this->assertFalse(Hash::check('Senha@123!', $fresh->password));

        // O próprio token usado na requisição de exclusão também foi revogado
        // — sem essa linha no banco, uma requisição real (fora deste teste,
        // onde o guard não fica em cache entre chamadas) não autentica mais.
        $this->assertDatabaseMissing('personal_access_tokens', [
            'id' => $token->accessToken->id,
        ]);
    }

    public function test_remove_conta_social_only_nao_exige_senha_atual(): void
    {
        // Conta 100% social (login via Google/Apple) nunca define senha —
        // exigir current_password bloquearia pra sempre a exclusão (ver
        // .specs/login-social-google-apple.md, §7).
        $user = User::factory()->create(['google_id' => 'google-sub-delete']);
        DB::table('users')->where('id', $user->id)->update(['password' => null]);

        $token = $user->createToken('access');

        $this->withToken($token->plainTextToken)
            ->deleteJson('/api/user/account')
            ->assertNoContent();

        $this->assertNotNull(User::find($user->id)->account_deleted_at);
    }

    public function test_remove_conta_rejeita_senha_atual_incorreta(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('Senha@123!'),
        ]);

        $this->actingAs($user)
            ->deleteJson('/api/user/account', ['current_password' => 'Errada@123!'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');

        $this->assertNull($user->fresh()->deleted_at);
    }

    public function test_remove_conta_apaga_avatar_do_proprio_usuario(): void
    {
        Storage::fake('public');
        $user = User::factory()->create([
            'password' => Hash::make('Senha@123!'),
        ]);

        $avatarUrl = $this->actingAs($user)
            ->postJson('/api/user/avatar', ['avatar' => UploadedFile::fake()->image('selfie.jpg')])
            ->json('data.avatar_url');
        $avatarPath = str_replace('/storage/', '', $avatarUrl);
        Storage::disk('public')->assertExists($avatarPath);

        $this->actingAs($user)
            ->deleteJson('/api/user/account', ['current_password' => 'Senha@123!'])
            ->assertNoContent();

        Storage::disk('public')->assertMissing($avatarPath);
    }

    /** Tentativa de troca de senha com a senha atual informada. */
    private function tentaTrocarSenha(User $user, string $senhaAtual)
    {
        return $this->actingAs($user)->putJson('/api/user/password', [
            'current_password' => $senhaAtual,
            'password' => 'NovaSenha@123!',
            'password_confirmation' => 'NovaSenha@123!',
        ]);
    }

    public function test_troca_de_senha_tem_throttle_ativo(): void
    {
        $user = User::factory()->create(['password' => Hash::make('Senha@123!')]);

        $this->tentaTrocarSenha($user, 'Senha@123!')
            ->assertNoContent()
            ->assertHeader('X-RateLimit-Limit');
    }

    public function test_troca_de_senha_bloqueia_brute_force_da_senha_atual(): void
    {
        // Sem teto, PUT /user/password é um oráculo de brute-force da senha
        // atual pra quem já tem um access token roubado: a regra
        // `current_password` é um Hash::check puro, e o limite de 5/min do
        // auth.login não cobre esta rota porque o atacante nunca faz login.
        $user = User::factory()->create(['password' => Hash::make('Senha@123!')]);

        for ($i = 0; $i < 5; $i++) {
            $this->tentaTrocarSenha($user, 'Errada@123!')->assertStatus(422);
        }

        $this->tentaTrocarSenha($user, 'Errada@123!')
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_remocao_de_conta_divide_o_limite_com_a_troca_de_senha(): void
    {
        // Balde único entre as duas rotas: senão o atacante somaria 5
        // tentativas em /user/password com mais 5 em /user/account e dobraria
        // as chances por minuto.
        $user = User::factory()->create(['password' => Hash::make('Senha@123!')]);

        for ($i = 0; $i < 5; $i++) {
            $this->tentaTrocarSenha($user, 'Errada@123!')->assertStatus(422);
        }

        $this->actingAs($user)
            ->deleteJson('/api/user/account', ['current_password' => 'Errada@123!'])
            ->assertStatus(429);

        // O 429 barrou antes do controller — a conta segue intacta.
        $this->assertNull($user->fresh()->account_deleted_at);
    }

    public function test_limite_de_confirmacao_de_senha_e_por_usuario(): void
    {
        // Chave por usuário, não por IP: um usuário sob ataque não pode
        // travar a troca de senha de terceiros (em teste todos compartilham
        // 127.0.0.1, então chavear por IP reprovaria aqui).
        $alvo = User::factory()->create(['password' => Hash::make('Senha@123!')]);
        $outro = User::factory()->create(['password' => Hash::make('Senha@123!')]);

        for ($i = 0; $i < 5; $i++) {
            $this->tentaTrocarSenha($alvo, 'Errada@123!')->assertStatus(422);
        }
        $this->tentaTrocarSenha($alvo, 'Errada@123!')->assertStatus(429);

        $this->tentaTrocarSenha($outro, 'Senha@123!')->assertNoContent();
    }
}
