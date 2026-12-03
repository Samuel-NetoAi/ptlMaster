<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureUserIsNotBanned
{
    public function handle(Request $request, Closure $next): Response
    {
        if ($request->user()?->is_banned) {
            return response()->json([
                'error' => [
                    'code' => 'BANNED',
                    'message' => 'Sua conta foi suspensa. Entre em contato com o suporte.',
                    'details' => null,
                ],
            ], 403);
        }

        return $next($request);
    }
}
