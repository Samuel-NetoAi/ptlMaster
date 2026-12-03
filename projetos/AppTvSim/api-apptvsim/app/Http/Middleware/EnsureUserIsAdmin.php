<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureUserIsAdmin
{
    /**
     * Protege rotas de admin.
     *
     * Uso sem argumento: qualquer role de admin pode acessar.
     * Uso com argumento: middleware('admin:super_admin') — só super_admin passa.
     * Múltiplos: middleware('admin:super_admin,editor') — super_admin ou editor passam.
     */
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (! $user?->isAdmin()) {
            return $this->forbidden('Acesso restrito a administradores.');
        }

        if (! empty($roles) && ! $user->hasAdminRole(...$roles)) {
            return $this->forbidden('Permissão insuficiente para esta ação.');
        }

        return $next($request);
    }

    private function forbidden(string $message): Response
    {
        return response()->json([
            'error' => [
                'code' => 'FORBIDDEN',
                'message' => $message,
                'details' => null,
            ],
        ], 403);
    }
}
