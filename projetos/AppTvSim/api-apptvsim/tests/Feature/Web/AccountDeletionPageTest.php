<?php

namespace Tests\Feature\Web;

use App\Models\User;
use App\Services\AccountDeletionService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AccountDeletionPageTest extends TestCase
{
    use RefreshDatabase;

    public function test_exibe_formulario_publico(): void
    {
        $this->get('/conta/excluir')
            ->assertOk()
            ->assertSee('Excluir sua conta')
            ->assertSee('E-mail')
            ->assertSee('Senha');
    }

    public function test_exclui_a_conta_com_credenciais_validas(): void
    {
        $user = User::factory()->create([
            'email' => 'adeus@example.com',
            'password' => Hash::make('Senha@Forte1'),
        ]);
        // Sessão existente do app — precisa cair junto com a exclusão.
        $user->createToken('app', ['access']);

        $this->post('/conta/excluir', [
            'email' => 'adeus@example.com',
            'password' => 'Senha@Forte1',
            'confirmacao' => '1',
        ])
            ->assertOk()
            ->assertSee('Conta excluída');

        $user->refresh();
        $this->assertNotNull($user->account_deleted_at);
        $this->assertSame('Usuário removido', $user->name);
        $this->assertStringContainsString('@tvsimbrasil.invalid', $user->email);
        $this->assertSame(0, $user->tokens()->count());
    }

    public function test_senha_errada_nao_exclui(): void
    {
        $user = User::factory()->create([
            'email' => 'dono@example.com',
            'password' => Hash::make('Senha@Forte1'),
        ]);

        $this->post('/conta/excluir', [
            'email' => 'dono@example.com',
            'password' => 'senha-errada',
            'confirmacao' => '1',
        ])
            ->assertOk()
            ->assertSee('E-mail ou senha inválidos');

        $this->assertNull($user->fresh()->account_deleted_at);
    }

    public function test_email_inexistente_nao_exclui(): void
    {
        // Mesma mensagem genérica do teste acima — não dá pra diferenciar
        // "e-mail não existe" de "senha errada" pela resposta.
        $this->post('/conta/excluir', [
            'email' => 'ninguem@example.com',
            'password' => 'qualquer-coisa',
            'confirmacao' => '1',
        ])
            ->assertOk()
            ->assertSee('E-mail ou senha inválidos');
    }

    public function test_sem_marcar_a_confirmacao_nao_exclui(): void
    {
        $user = User::factory()->create([
            'email' => 'dono@example.com',
            'password' => Hash::make('Senha@Forte1'),
        ]);

        $this->post('/conta/excluir', [
            'email' => 'dono@example.com',
            'password' => 'Senha@Forte1',
        ])
            ->assertSessionHasErrors('confirmacao');

        $this->assertNull($user->fresh()->account_deleted_at);
    }

    public function test_conta_ja_excluida_nao_e_encontrada_pelo_email_original(): void
    {
        // Depois de excluída, o e-mail original vira @tvsimbrasil.invalid — uma
        // segunda tentativa com o e-mail antigo não encontra mais ninguém, sem
        // precisar de nenhuma checagem extra de "já foi excluída".
        $user = User::factory()->create([
            'email' => 'dono@example.com',
            'password' => Hash::make('Senha@Forte1'),
        ]);
        app(AccountDeletionService::class)->delete($user);

        $this->post('/conta/excluir', [
            'email' => 'dono@example.com',
            'password' => 'Senha@Forte1',
            'confirmacao' => '1',
        ])
            ->assertOk()
            ->assertSee('E-mail ou senha inválidos');
    }

    public function test_endpoint_da_api_continua_excluindo_pelo_mesmo_caminho(): void
    {
        // Guarda contra regressão: a API (senha, autenticada) e a página web
        // (e-mail + senha, pública) precisam produzir o mesmo estado final.
        $user = User::factory()->create(['password' => Hash::make('Senha@Forte1')]);

        $this->actingAs($user)
            ->deleteJson('/api/user/account', ['current_password' => 'Senha@Forte1'])
            ->assertNoContent();

        $user->refresh();
        $this->assertNotNull($user->account_deleted_at);
        $this->assertSame('Usuário removido', $user->name);
        $this->assertStringContainsString('@tvsimbrasil.invalid', $user->email);
    }
}
