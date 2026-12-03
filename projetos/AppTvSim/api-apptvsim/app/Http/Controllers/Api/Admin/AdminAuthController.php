<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\AdminLoginRequest;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Laravel\Sanctum\PersonalAccessToken;

class AdminAuthController extends Controller
{
    public function login(AdminLoginRequest $request): JsonResponse
    {
        if (! Auth::attempt($request->only('email', 'password'))) {
            return $this->invalidCredentials();
        }

        /** @var User $user */
        $user = Auth::user();

        // Mesma resposta de "senha errada" — senão um 403 aqui vira oráculo pra
        // credential stuffing descobrir quais e-mails/senhas são válidos,
        // mesmo que a conta não seja admin.
        if (! $user->isAdmin()) {
            Auth::logout();

            return $this->invalidCredentials();
        }

        if ($user->is_banned) {
            Auth::logout();

            return $this->forbidden('Conta suspensa. Entre em contato com o suporte.');
        }

        // Revoga apenas tokens admin — não toca em tokens de sessão regular (Flutter)
        $user->tokens()->whereIn('name', ['admin_access', 'admin_refresh'])->delete();

        return $this->tokenResponse($user);
    }

    public function refresh(Request $request): JsonResponse
    {
        $raw = $request->input('refresh_token');

        if (! $raw) {
            return response()->json(['error' => ['code' => 'UNAUTHENTICATED']], 401);
        }

        $tokenModel = PersonalAccessToken::findToken($raw);

        // Valida: token deve existir, ser do tipo admin_refresh e não ter expirado
        if (
            ! $tokenModel
            || $tokenModel->name !== 'admin_refresh'
            || ($tokenModel->expires_at !== null && $tokenModel->expires_at->isPast())
        ) {
            return response()->json(['error' => ['code' => 'UNAUTHENTICATED']], 401);
        }

        /** @var User $user */
        $user = $tokenModel->tokenable;

        if (! $user->isAdmin()) {
            return $this->forbidden('Acesso restrito a administradores.');
        }

        if ($user->is_banned) {
            return $this->forbidden('Conta suspensa.');
        }

        $user->tokens()->where('name', 'admin_access')->delete();

        $expirationMinutes = (int) config('sanctum.access_token_ttl_minutes');
        $expiresAt = Carbon::now()->addMinutes($expirationMinutes);
        $access = $user->createToken('admin_access', ['*'], $expiresAt);

        return response()->json([
            'data' => [
                'access_token' => $access->plainTextToken,
                'expires_in' => $expirationMinutes * 60,
                'expires_at' => $expiresAt->toIso8601String(),
            ],
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $user->currentAccessToken()->delete();
        // Sem isso, o admin_refresh_token (30 dias) continuaria válido após o logout.
        $user->tokens()->where('name', 'admin_refresh')->delete();

        return response()->json(null, 204);
    }

    public function me(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->formatUser($request->user())]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function tokenResponse(User $user): JsonResponse
    {
        $expirationMinutes = (int) config('sanctum.access_token_ttl_minutes');
        $expiresAt = Carbon::now()->addMinutes($expirationMinutes);

        $access = $user->createToken('admin_access', ['*'], $expiresAt);
        // Refresh token só renova o access — sem ability 'access' não acessa rotas protegidas.
        $refresh = $user->createToken('admin_refresh', ['refresh'], Carbon::now()->addDays(30));

        return response()->json([
            'data' => [
                'access_token' => $access->plainTextToken,
                'refresh_token' => $refresh->plainTextToken,
                'token_type' => 'Bearer',
                'expires_in' => $expirationMinutes * 60,
                'expires_at' => $expiresAt->toIso8601String(),
                'user' => $this->formatUser($user),
            ],
        ]);
    }

    private function formatUser(User $user): array
    {
        return [
            'id' => $user->uuid,
            'name' => $user->name,
            'email' => $user->email,
            'is_admin' => (bool) $user->is_admin,
            'admin_role' => $user->admin_role,
        ];
    }

    private function forbidden(string $message): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'FORBIDDEN',
                'message' => $message,
                'details' => null,
            ],
        ], 403);
    }

    private function invalidCredentials(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'UNAUTHENTICATED',
                'message' => 'Credenciais inválidas.',
                'details' => null,
            ],
        ], 401);
    }
}
