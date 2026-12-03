<?php

namespace App\Http\Controllers\Api\Admin;

use App\Enums\AdminRole;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\InviteAdminRequest;
use App\Mail\AdminInvitationMail;
use App\Models\AdminInvitation;
use App\Models\User;
use App\Services\Auth\PasswordResetCodeBroker;
use Carbon\Carbon;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class AdminUserController extends Controller
{
    public function __construct(private readonly PasswordResetCodeBroker $passwordResetCodes) {}

    // ── Usuários do app ───────────────────────────────────────────────────────

    public function index(Request $request): JsonResponse
    {
        $query = User::query()->where('is_admin', false);

        if ($request->filled('search')) {
            $query->where(function ($q) use ($request) {
                $q->where('name', 'like', '%'.$request->input('search').'%')
                    ->orWhere('email', 'like', '%'.$request->input('search').'%');
            });
        }

        $status = $request->input('status', 'all');
        if ($status === 'banned') {
            $query->where('is_banned', true);
        } elseif ($status === 'active') {
            $query->where('is_banned', false);
        }

        $perPage = min(max((int) $request->input('per_page', 20), 1), 100);
        $paginator = $query->latest('created_at')->paginate($perPage);

        return response()->json([
            'data' => collect($paginator->items())->map(fn (User $u) => $this->formatUser($u)),
            'meta' => [
                'total' => $paginator->total(),
                'per_page' => $paginator->perPage(),
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
            ],
        ]);
    }

    public function show(string $uuid): JsonResponse
    {
        $user = User::where('uuid', $uuid)->firstOrFail();

        return response()->json(['data' => $this->formatUser($user)]);
    }

    public function ban(Request $request, string $uuid): JsonResponse
    {
        $user = $this->resolveAppUser($uuid);

        $payload = $request->validate([
            'reason' => ['nullable', 'string', 'max:500'],
        ]);

        $user->is_banned = true;
        $user->banned_at = now();
        $user->banned_reason = $payload['reason'] ?? null;
        $user->save();

        // Revoga todos os tokens ativos do usuário
        $user->tokens()->delete();

        return response()->json(['data' => ['is_banned' => true, 'banned_at' => $user->banned_at?->toIso8601String()]]);
    }

    public function unban(string $uuid): JsonResponse
    {
        $user = $this->resolveAppUser($uuid);

        $user->is_banned = false;
        $user->banned_at = null;
        $user->banned_reason = null;
        $user->save();

        return response()->json(['data' => ['is_banned' => false]]);
    }

    public function resetPassword(string $uuid): JsonResponse
    {
        $user = User::where('uuid', $uuid)->firstOrFail();

        $this->passwordResetCodes->sendCode($user);

        return response()->json([
            'data' => ['message' => 'Código de redefinição de senha enviado para '.$user->email.'.'],
        ]);
    }

    // ── Admins do painel ──────────────────────────────────────────────────────

    public function admins(Request $request): JsonResponse
    {
        $query = User::where('is_admin', true);

        if ($request->filled('search')) {
            $query->where(function ($q) use ($request) {
                $q->where('name', 'like', '%'.$request->input('search').'%')
                    ->orWhere('email', 'like', '%'.$request->input('search').'%');
            });
        }

        if ($request->filled('role')) {
            $query->where('admin_role', $request->input('role'));
        }

        return response()->json([
            'data' => $query->latest('created_at')
                ->get()
                ->map(fn (User $u) => $this->formatAdmin($u)),
        ]);
    }

    public function updateRole(Request $request, string $uuid): JsonResponse
    {
        $payload = $request->validate([
            'role' => ['required', Rule::enum(AdminRole::class)],
        ]);

        $user = User::where('uuid', $uuid)->firstOrFail();

        // Super-admin não pode rebaixar a si mesmo
        if ($user->id === $request->user()->id) {
            throw ValidationException::withMessages([
                'role' => 'Você não pode alterar seu próprio papel.',
            ]);
        }

        $user->is_admin = true;
        $user->admin_role = $payload['role'];
        $user->save();

        return response()->json(['data' => $this->formatAdmin($user->fresh())]);
    }

    public function removeAdminRole(Request $request, string $uuid): JsonResponse
    {
        $user = User::where('uuid', $uuid)->firstOrFail();

        if ($user->id === $request->user()->id) {
            throw ValidationException::withMessages([
                'role' => 'Você não pode remover seu próprio acesso de admin.',
            ]);
        }

        $user->is_admin = false;
        $user->admin_role = null;
        $user->save();
        $user->tokens()->delete();

        return response()->json(['data' => ['admin_role' => null]]);
    }

    // ── Convites ──────────────────────────────────────────────────────────────

    public function invite(InviteAdminRequest $request): JsonResponse
    {
        /** @var User $inviter */
        $inviter = $request->user();
        $payload = $request->validated();

        // Token em claro só trafega na resposta/e-mail; no banco guardamos o hash.
        $plainToken = Str::random(64);

        try {
            // Cancela convites pendentes anteriores para o mesmo email
            AdminInvitation::where('email', $payload['email'])
                ->whereNull('accepted_at')
                ->delete();

            $invitation = AdminInvitation::create([
                'email' => $payload['email'],
                'role' => $payload['role'],
                'token' => AdminInvitation::hashToken($plainToken),
                'invited_by_id' => $inviter->id,
                'expires_at' => Carbon::now()->addHours(48),
            ]);
        } catch (UniqueConstraintViolationException) {
            // Duas requisições concorrentes convidando o mesmo e-mail — a outra
            // venceu a corrida (unique em pending_email, ver #12 da auditoria).
            return response()->json([
                'error' => [
                    'code' => 'CONFLICT',
                    'message' => 'Já existe um convite pendente para esse e-mail. Tente novamente.',
                    'details' => null,
                ],
            ], 409);
        }

        $invitation->load('invitedBy');
        Mail::to($payload['email'])->send(new AdminInvitationMail($invitation, $plainToken));

        return response()->json([
            'data' => [
                'email' => $invitation->email,
                'role' => $invitation->role,
                'expires_at' => $invitation->expires_at->toIso8601String(),
                // Token em claro só na resposta em local/testing (sem mailer real
                // configurado); em produção trafega exclusivamente pelo e-mail.
                ...(app()->environment(['local', 'testing']) ? ['token' => $plainToken] : []),
            ],
        ], 201);
    }

    public function invitations(): JsonResponse
    {
        $invitations = AdminInvitation::with('invitedBy')
            ->latest()
            ->get()
            ->map(fn (AdminInvitation $i) => [
                'id' => $i->id,
                'email' => $i->email,
                'role' => $i->role,
                'invited_by' => $i->invitedBy->name,
                'expires_at' => $i->expires_at->toIso8601String(),
                'accepted_at' => $i->accepted_at?->toIso8601String(),
                'status' => $i->isAccepted() ? 'accepted' : ($i->isExpired() ? 'expired' : 'pending'),
            ]);

        return response()->json(['data' => $invitations]);
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    private function resolveAppUser(string $uuid): User
    {
        $user = User::where('uuid', $uuid)->firstOrFail();

        if ($user->is_admin) {
            throw ValidationException::withMessages([
                'user' => 'Não é possível aplicar esta ação a um administrador.',
            ]);
        }

        return $user;
    }

    private function formatUser(User $user): array
    {
        return [
            'id' => $user->uuid,
            'name' => $user->name,
            'email' => $user->email,
            'avatar_url' => $user->avatar_url,
            'is_banned' => $user->is_banned,
            'banned_at' => $user->banned_at?->toIso8601String(),
            'banned_reason' => $user->banned_reason,
            'created_at' => $user->created_at?->toIso8601String(),
        ];
    }

    private function formatAdmin(User $user): array
    {
        return [
            'id' => $user->uuid,
            'name' => $user->name,
            'email' => $user->email,
            'avatar_url' => $user->avatar_url,
            'admin_role' => $user->admin_role,
            'is_banned' => $user->is_banned,
            'created_at' => $user->created_at?->toIso8601String(),
        ];
    }
}
