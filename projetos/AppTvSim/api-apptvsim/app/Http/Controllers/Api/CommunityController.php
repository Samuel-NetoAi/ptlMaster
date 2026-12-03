<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\StoreCommunityInvitationRequest;
use App\Http\Requests\StoreCommunityRequest;
use App\Http\Requests\UpdateCommunityRequest;
use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CommunityController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $term = trim((string) $request->query('q', ''));
        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);

        $query = Community::query()
            ->where(function ($q) use ($user) {
                $q->where('visibility', 'public')
                    ->orWhereHas('members', fn ($m) => $m
                        ->where('user_id', $user->id)
                        ->where('status', 'active'));
            })
            ->withCount(['members as member_count' => fn ($q) => $q->where('status', 'active')])
            ->with(['members' => fn ($q) => $q
                ->where('user_id', $user->id)
                ->where('role', 'admin')
                ->where('status', 'active')]);

        if ($term !== '') {
            $query->searchName($term);
        }

        $paginator = $query
            ->orderBy('name')
            ->orderBy('id')
            ->cursorPaginate($perPage, ['*'], 'cursor');

        return response()->json([
            'data' => collect($paginator->items())->map(
                fn (Community $c) => $this->formatCommunityListItem($c)
            ),
            'meta' => [
                'next_cursor' => $paginator->nextCursor()?->encode(),
                'has_more' => $paginator->hasMorePages(),
            ],
        ]);
    }

    public function store(StoreCommunityRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $data = $request->validated();

        $community = DB::transaction(function () use ($data, $user) {
            $community = Community::create([
                'name' => $data['name'],
                'description' => $data['description'] ?? null,
                'visibility' => $data['visibility'] ?? 'public',
                'created_by_id' => $user->id,
            ]);

            CommunityMember::create([
                'community_id' => $community->id,
                'user_id' => $user->id,
                'role' => 'admin',
                'status' => 'active',
                'joined_at' => now(),
            ]);

            return $community;
        });

        return response()->json([
            'data' => $this->formatCommunity($community, $user),
        ], 201);
    }

    public function show(Request $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        // Mesma regra de visibilidade do index(): comunidade privada só é
        // visível pra quem já é membro ativo — achado da auditoria de
        // segurança de 2026-07-21 (endpoint vazava metadado de comunidade
        // privada pra qualquer usuário autenticado).
        if ($community->isPrivate() && ! $community->hasActiveMember($user)) {
            return response()->json([
                'error' => [
                    'code' => 'FORBIDDEN',
                    'message' => 'Esta comunidade é privada. Você precisa ser membro para visualizá-la.',
                    'details' => null,
                ],
            ], 403);
        }

        return response()->json([
            'data' => $this->formatCommunity($community, $user),
        ]);
    }

    public function join(Request $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        $member = CommunityMember::query()
            ->where('community_id', $community->id)
            ->where('user_id', $user->id)
            ->first();

        if ($member === null) {
            // createOrFirst é race-safe: em violação de unique (community_id+user_id)
            // retorna o registro existente em vez de 500 (double-tap/retry de rede).
            $member = CommunityMember::query()->createOrFirst(
                ['community_id' => $community->id, 'user_id' => $user->id],
                $community->isPrivate()
                    ? ['role' => 'member', 'status' => 'requested']
                    : ['role' => 'member', 'status' => 'active', 'joined_at' => now()],
            );
        } elseif ($member->status === 'invited') {
            // Convite pendente de admin (TV-94) — esta chamada é o "aceite".
            $member->update(['status' => 'active', 'joined_at' => now()]);
        }
        // status já 'active' ou 'requested': idempotente, nada a fazer.

        return response()->json([
            'data' => $this->formatMembership($community, $member),
        ], $member->wasRecentlyCreated ? 201 : 200);
    }

    public function invite(StoreCommunityInvitationRequest $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $admin */
        $admin = $request->user();

        if (! $community->hasActiveAdmin($admin)) {
            return response()->json([
                'error' => [
                    'code' => 'FORBIDDEN',
                    'message' => 'Apenas administradores da comunidade podem convidar membros.',
                    'details' => null,
                ],
            ], 403);
        }

        $email = trim($request->validated('email'));
        // Banido tratado como "não encontrado", não como um 403 à parte: um 403
        // distinto revelaria pra qualquer usuário comum (basta criar 1 comunidade
        // de graça) se um e-mail específico pertence a uma conta banida — vazamento
        // de status de moderação. Achado da auditoria de segurança de 2026-07-09.
        $invitee = User::where('email', $email)->where('is_banned', false)->first();

        if ($invitee === null) {
            return response()->json([
                'error' => ['code' => 'NOT_FOUND', 'message' => 'Nenhum usuário encontrado com este e-mail.', 'details' => null],
            ], 404);
        }

        $member = CommunityMember::query()
            ->where('community_id', $community->id)
            ->where('user_id', $invitee->id)
            ->first();

        if ($member === null) {
            // createOrFirst é race-safe: em violação de unique (community_id+user_id)
            // retorna o registro existente em vez de 500 (double-tap/retry de rede).
            $member = CommunityMember::query()->createOrFirst(
                ['community_id' => $community->id, 'user_id' => $invitee->id],
                ['role' => 'member', 'status' => 'invited', 'invited_by_id' => $admin->id],
            );
        }
        // Já existe linha (active, invited ou requested): idempotente, não altera nada.
        // Especificamente NÃO promove um 'requested' pra 'active' — ver spec TV-94 §0/§9.

        return response()->json([
            'data' => $this->formatCommunityMember($member, $invitee),
        ], $member->wasRecentlyCreated ? 201 : 200);
    }

    public function update(UpdateCommunityRequest $request, string $communityId): JsonResponse
    {
        $community = $this->resolveCommunity($communityId);

        /** @var User $user */
        $user = $request->user();

        if (! $community->hasActiveAdmin($user)) {
            return response()->json([
                'error' => [
                    'code' => 'FORBIDDEN',
                    'message' => 'Apenas administradores da comunidade podem editá-la.',
                    'details' => null,
                ],
            ], 403);
        }

        $community->fill($request->validated())->save();

        return response()->json([
            'data' => $this->formatCommunity($community->fresh(), $user),
        ]);
    }

    /**
     * Lookup manual em vez de route-model binding — SubstituteBindings roda
     * antes de qualquer middleware de rota na lista de prioridade do
     * Laravel (inclusive resolve.canal), então um binding implícito
     * resolveria a Community ANTES do CanalScope saber qual é o canal da
     * request, abrindo IDOR cross-canal (mesmo padrão de
     * ContentController::show/ShortsController::resolveShort).
     */
    private function resolveCommunity(string $communityId): Community
    {
        return Community::query()->where('uuid', $communityId)->firstOrFail();
    }

    private function formatCommunity(Community $community, User $user): array
    {
        return [
            'id' => $community->uuid,
            'name' => $community->name,
            'description' => $community->description,
            'visibility' => $community->visibility,
            'member_count' => $community->members()->where('status', 'active')->count(),
            'is_admin' => $community->hasActiveAdmin($user),
            'created_at' => $community->created_at?->toIso8601String(),
        ];
    }

    private function formatCommunityListItem(Community $community): array
    {
        return [
            'id' => $community->uuid,
            'name' => $community->name,
            'description' => $community->description,
            'visibility' => $community->visibility,
            'member_count' => $community->member_count,
            'is_admin' => $community->members->isNotEmpty(),
            'created_at' => $community->created_at?->toIso8601String(),
        ];
    }

    private function formatMembership(Community $community, CommunityMember $member): array
    {
        return [
            'community_id' => $community->uuid,
            'role' => $member->role,
            'status' => $member->status,
            'joined_at' => $member->joined_at?->toIso8601String(),
        ];
    }

    private function formatCommunityMember(CommunityMember $member, User $target): array
    {
        return [
            'user' => [
                'id' => $target->uuid,
                'name' => $target->name,
                'avatar_url' => $target->avatar_url,
            ],
            'role' => $member->role,
            'status' => $member->status,
            'joined_at' => $member->joined_at?->toIso8601String(),
        ];
    }
}
