<?php

namespace App\Http\Controllers\Api\Auth;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\LoginRequest;
use App\Http\Requests\Auth\RegisterRequest;
use App\Http\Requests\Auth\ResetPasswordRequest;
use App\Http\Requests\Auth\SocialLoginRequest;
use App\Models\User;
use App\Services\Auth\AuthSessionIssuer;
use App\Services\Auth\MailDeliveryConfiguration;
use App\Services\Auth\PasswordResetCodeBroker;
use App\Services\Auth\Social\SocialTokenInvalidException;
use App\Services\Auth\SocialAuthService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Laravel\Sanctum\PersonalAccessToken;

class AuthController extends Controller
{
    public function __construct(private readonly PasswordResetCodeBroker $passwordResetCodes) {}

    public function register(RegisterRequest $request): JsonResponse
    {
        $user = User::create([
            'name' => $request->name,
            'email' => $request->email,
            'password' => Hash::make($request->password),
        ]);

        return $this->tokenResponse($user, $this->resolveDeviceName($request), 201);
    }

    public function login(LoginRequest $request): JsonResponse
    {
        if (! Auth::attempt($request->only('email', 'password'))) {
            return response()->json([
                'error' => [
                    'code' => 'UNAUTHENTICATED',
                    'message' => 'Credenciais inválidas.',
                    'details' => null,
                ],
            ], 401);
        }

        /** @var User $user */
        $user = Auth::user();

        if ($user->is_banned) {
            return response()->json([
                'error' => [
                    'code' => 'BANNED',
                    'message' => 'Sua conta foi suspensa. Entre em contato com o suporte.',
                    'details' => null,
                ],
            ], 403);
        }

        $device = $this->resolveDeviceName($request);

        // Revoga a sessão anterior do MESMO dispositivo — evita proliferação de
        // tokens quando o mesmo device faz login de novo. Outros dispositivos
        // (nomes diferentes) não são afetados.
        $user->tokens()->where('name', "access:{$device}")->delete();
        $user->tokens()->where('name', "refresh:{$device}")->delete();

        return $this->tokenResponse($user, $device);
    }

    public function loginWithGoogle(SocialLoginRequest $request, SocialAuthService $socialAuth): JsonResponse
    {
        return $this->handleSocialLogin('google', $request, $socialAuth);
    }

    public function loginWithApple(SocialLoginRequest $request, SocialAuthService $socialAuth): JsonResponse
    {
        return $this->handleSocialLogin('apple', $request, $socialAuth);
    }

    private function handleSocialLogin(string $provider, SocialLoginRequest $request, SocialAuthService $socialAuth): JsonResponse
    {
        try {
            $identity = $socialAuth->resolveIdentity($provider, $request->validated('id_token'));
        } catch (SocialTokenInvalidException) {
            return response()->json([
                'error' => [
                    'code' => 'INVALID_SOCIAL_TOKEN',
                    'message' => 'Não foi possível verificar sua conta.',
                    'details' => null,
                ],
            ], 401);
        }

        $column = $provider === 'google' ? 'google_id' : 'apple_id';
        $user = User::where($column, $identity->sub)->first();
        $wasCreated = false;

        if (! $user) {
            // Sem e-mail verificado não dá pra criar nem vincular conta com
            // segurança — 'users.email' é obrigatório e único, e vincular por
            // e-mail não confirmado abriria account takeover.
            if ($identity->email === null || ! $identity->emailVerified) {
                return response()->json([
                    'error' => [
                        'code' => 'SOCIAL_EMAIL_NOT_VERIFIED',
                        'message' => 'Não foi possível confirmar seu e-mail com o provedor.',
                        'details' => null,
                    ],
                ], 422);
            }

            $existingByEmail = User::where('email', $identity->email)->first();

            if ($existingByEmail !== null) {
                $existingByEmail->{$column} = $identity->sub;
                $existingByEmail->save();
                $user = $existingByEmail;
            } else {
                $user = User::create([
                    'name' => $identity->name ?? Str::before($identity->email, '@'),
                    'email' => $identity->email,
                ]);
                $user->email_verified_at = now();
                $user->{$column} = $identity->sub;
                $user->save();
                $wasCreated = true;
            }
        }

        if ($user->is_banned) {
            return response()->json([
                'error' => [
                    'code' => 'BANNED',
                    'message' => 'Sua conta foi suspensa. Entre em contato com o suporte.',
                    'details' => null,
                ],
            ], 403);
        }

        $device = $this->resolveDeviceName($request);

        // Mesmo padrão do login() tradicional: revoga a sessão anterior do
        // MESMO dispositivo antes de emitir novos tokens.
        $user->tokens()->where('name', "access:{$device}")->delete();
        $user->tokens()->where('name', "refresh:{$device}")->delete();

        return $this->tokenResponse($user, $device, $wasCreated ? 201 : 200);
    }

    public function refresh(Request $request): JsonResponse
    {
        $raw = $request->input('refresh_token');

        if (! $raw) {
            return $this->unauthenticated();
        }

        $tokenModel = PersonalAccessToken::findToken($raw);

        if (
            ! $tokenModel
            || ! str_starts_with($tokenModel->name, 'refresh:')
            || ($tokenModel->expires_at !== null && $tokenModel->expires_at->isPast())
        ) {
            return $this->unauthenticated();
        }

        /** @var User $user */
        $user = $tokenModel->tokenable;

        if ($user->is_banned) {
            return response()->json([
                'error' => ['code' => 'FORBIDDEN', 'message' => 'Conta suspensa.', 'details' => null],
            ], 403);
        }

        // Só revoga o access token do MESMO dispositivo do refresh usado —
        // renovar a sessão do celular não pode derrubar a sessão do tablet.
        $device = substr($tokenModel->name, strlen('refresh:'));
        $user->tokens()->where('name', "access:{$device}")->delete();

        $expirationMinutes = (int) config('sanctum.access_token_ttl_minutes');
        $expiresAt = Carbon::now()->addMinutes($expirationMinutes);
        $access = $user->createToken("access:{$device}", ['*'], $expiresAt);

        return response()->json([
            'data' => [
                'access_token' => $access->plainTextToken,
                'token_type' => 'Bearer',
                'expires_in' => $expirationMinutes * 60,
                'expires_at' => $expiresAt->toIso8601String(),
            ],
        ]);
    }

    public function forgotPassword(Request $request): JsonResponse
    {
        $request->validate(['email' => ['required', 'string', 'email']]);

        // Conferir antes de consultar a conta: a indisponibilidade não pode
        // revelar se um endereço está cadastrado.
        if (app()->isProduction() && ! app(MailDeliveryConfiguration::class)->allowsDelivery()) {
            return response()->json([
                'error' => [
                    'code' => 'PASSWORD_RESET_MAIL_UNAVAILABLE',
                    'message' => 'O envio de recuperação está indisponível. Tente novamente mais tarde.',
                    'details' => null,
                ],
            ], 503);
        }

        $user = User::where('email', $request->input('email'))->first();

        if ($user) {
            $this->passwordResetCodes->sendCode($user);
        }

        // Resposta genérica — não revela se o e-mail existe no sistema
        return response()->json([
            'data' => ['message' => 'Se esse e-mail estiver cadastrado, você receberá um código em instantes.'],
        ]);
    }

    public function resetPassword(ResetPasswordRequest $request): JsonResponse
    {
        $this->passwordResetCodes->resetPassword(
            $request->validated('email'),
            $request->validated('code'),
            $request->validated('password'),
        );

        return response()->json([
            'data' => ['message' => 'Senha redefinida com sucesso. Faça login novamente.'],
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $currentToken = $user->currentAccessToken();
        $device = ($currentToken instanceof PersonalAccessToken && str_starts_with($currentToken->name, 'access:'))
            ? substr($currentToken->name, strlen('access:'))
            : null;

        $currentToken->delete();

        // Sem isso, o refresh_token (30 dias) daquele mesmo dispositivo continuaria
        // válido após o logout. Só o dispositivo atual é afetado — outras sessões
        // (outros devices) permanecem ativas.
        if ($device !== null) {
            $user->tokens()->where('name', "refresh:{$device}")->delete();
        }

        return response()->json(null, 204);
    }

    public function me(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->formatUser($request->user())]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    /**
     * Deriva um identificador de dispositivo a partir do input do cliente,
     * saneado para uso seguro em nomes de token (ex.: "access:{device}").
     * Sem device_name (clientes antigos), cai no dispositivo "default" — mesmo
     * comportamento de sessão única que existia antes do multi-device.
     */
    private function resolveDeviceName(Request $request): string
    {
        $raw = trim((string) $request->input('device_name', ''));
        if ($raw === '') {
            return 'default';
        }

        $sanitized = preg_replace('/[^A-Za-z0-9_\-]/', '', $raw);

        return $sanitized !== '' ? substr($sanitized, 0, 60) : 'default';
    }

    private function tokenResponse(User $user, string $device = 'default', int $status = 200): JsonResponse
    {
        return app(AuthSessionIssuer::class)->issue($user, $device, $status);
    }

    private function unauthenticated(): JsonResponse
    {
        return response()->json([
            'error' => ['code' => 'UNAUTHENTICATED', 'message' => 'Token inválido ou expirado.', 'details' => null],
        ], 401);
    }

    private function formatUser(User $user): array
    {
        return [
            'id' => $user->uuid,
            'name' => $user->name,
            'email' => $user->email,
            'avatar_url' => $user->avatar_url,
            'subscription_status' => 'inactive',
            'is_admin' => (bool) $user->is_admin,
            'admin_role' => $user->is_admin ? $user->admin_role : null,
        ];
    }
}
