<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Services\AccountDeletionService;
use Illuminate\Contracts\View\View;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

/**
 * Página pública de exclusão de conta — exigida pelas lojas (Google Play
 * "Data deletion" / App Store 5.1.1(v)) como URL acessível fora do app, pra
 * quem não tem o app instalado (desinstalou, trocou de aparelho, etc.).
 *
 * Autentica com e-mail + senha via Auth::once() — mesma verificação de
 * credencial do login, mas sem abrir sessão nem gravar cookie, já que a
 * única coisa que interessa aqui é confirmar "essa senha é da dona desse
 * e-mail?" antes de excluir. Mesmo padrão do fluxo in-app (DELETE
 * /user/account): pede senha, exclui na hora, revoga tudo.
 */
class AccountDeletionController extends Controller
{
    public function __construct(private readonly AccountDeletionService $deletion) {}

    public function show(): View
    {
        return view('account.delete', ['step' => 'form']);
    }

    public function destroy(Request $request): View
    {
        $request->validate([
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string'],
            'confirmacao' => ['required', 'accepted'],
        ]);

        if (! Auth::once($request->only('email', 'password'))) {
            // Mesma mensagem pra e-mail inexistente e pra senha errada — não
            // dá pista de quais e-mails têm conta aqui (mesmo cuidado do
            // auth.forgot_password).
            return view('account.delete', [
                'step' => 'form',
                'error' => 'E-mail ou senha inválidos.',
            ]);
        }

        /** @var User $user */
        $user = Auth::user();

        $this->deletion->delete($user);

        return view('account.delete', ['step' => 'done']);
    }
}
