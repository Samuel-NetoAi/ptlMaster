<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\AcceptInvitationRequest;
use App\Models\AdminInvitation;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class InvitationController extends Controller
{
    /**
     * Verifica um token de convite — permite pré-validar antes de exibir o formulário.
     */
    public function check(Request $request): JsonResponse
    {
        $invitation = AdminInvitation::findByPlainToken((string) $request->query('token', ''));

        if (! $invitation) {
            return $this->invalidToken();
        }

        if ($invitation->isExpired()) {
            return response()->json([
                'error' => ['code' => 'INVITATION_EXPIRED', 'message' => 'Este convite expirou.', 'details' => null],
            ], 410);
        }

        if ($invitation->isAccepted()) {
            return response()->json([
                'error' => ['code' => 'INVITATION_USED', 'message' => 'Este convite já foi utilizado.', 'details' => null],
            ], 409);
        }

        return response()->json([
            'data' => [
                'email' => $invitation->email,
                'role' => $invitation->role,
                'expires_at' => $invitation->expires_at->toIso8601String(),
            ],
        ]);
    }

    /**
     * Aceita o convite: cria ou promove o usuário e retorna tokens de acesso.
     */
    public function accept(AcceptInvitationRequest $request): JsonResponse
    {
        $invitation = AdminInvitation::findByPlainToken((string) $request->input('token'));

        if (! $invitation) {
            return $this->invalidToken();
        }

        if ($invitation->isExpired()) {
            return response()->json([
                'error' => ['code' => 'INVITATION_EXPIRED', 'message' => 'Este convite expirou.', 'details' => null],
            ], 410);
        }

        if ($invitation->isAccepted()) {
            return response()->json([
                'error' => ['code' => 'INVITATION_USED', 'message' => 'Este convite já foi utilizado.', 'details' => null],
            ], 409);
        }

        $user = User::firstOrNew(['email' => $invitation->email]);

        if ($user->exists && $user->is_banned) {
            return response()->json([
                'error' => [
                    'code' => 'BANNED',
                    'message' => 'Esta conta foi suspensa. Entre em contato com o suporte.',
                    'details' => null,
                ],
            ], 403);
        }

        // Cria/promove o usuário e consome o convite atomicamente.
        $user = DB::transaction(function () use ($request, $invitation, $user): User {
            $user->name = $request->input('name');
            $user->password = Hash::make($request->input('password'));
            $user->is_admin = true;
            $user->admin_role = $invitation->role;
            $user->save();

            $invitation->update(['accepted_at' => now()]);

            return $user;
        });

        $expirationMinutes = (int) config('sanctum.access_token_ttl_minutes');
        $expiresAt = Carbon::now()->addMinutes($expirationMinutes);

        // Nomeação consistente com AuthController (access:{device}) para que uma
        // eventual sessão criada aqui seja revogável pelos mesmos fluxos de
        // login/logout/refresh baseados em device.
        $access = $user->createToken('access:default', ['*'], $expiresAt);
        // Refresh token só renova o access — sem ability 'access' não acessa rotas protegidas.
        $refresh = $user->createToken('refresh:default', ['refresh'], Carbon::now()->addDays(30));

        return response()->json([
            'data' => [
                'access_token' => $access->plainTextToken,
                'refresh_token' => $refresh->plainTextToken,
                'token_type' => 'Bearer',
                'expires_in' => $expirationMinutes * 60,
                'expires_at' => $expiresAt->toIso8601String(),
                'user' => [
                    'id' => $user->uuid,
                    'name' => $user->name,
                    'email' => $user->email,
                    'admin_role' => $user->admin_role,
                ],
            ],
        ], 201);
    }

    private function invalidToken(): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'NOT_FOUND', 'message' => 'Token de convite inválido.', 'details' => null],
        ], 404);
    }
}
