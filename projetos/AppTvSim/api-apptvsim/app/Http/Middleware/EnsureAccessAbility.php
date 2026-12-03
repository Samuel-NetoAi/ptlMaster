<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Laravel\Sanctum\PersonalAccessToken;
use Symfony\Component\HttpFoundation\Response;

/**
 * Garante que a requisição não seja autenticada com um token de refresh.
 *
 * Access tokens têm ability '*' (passam); refresh tokens têm apenas 'refresh'
 * (são bloqueados). Sessão / TransientToken (uso interno e testes) e ausência
 * de token passam — só um PersonalAccessToken real sem a ability 'access' é barrado.
 *
 * Usado em conjunto com auth:sanctum, que já garante a autenticação.
 */
class EnsureAccessAbility
{
    public function handle(Request $request, Closure $next): Response
    {
        $token = $request->user()?->currentAccessToken();

        if ($token instanceof PersonalAccessToken && ! $token->can('access')) {
            return response()->json([
                'error' => [
                    'code' => 'INSUFFICIENT_TOKEN_ABILITY',
                    'message' => 'Este token não pode acessar este recurso.',
                    'details' => null,
                ],
            ], 403);
        }

        return $next($request);
    }
}
