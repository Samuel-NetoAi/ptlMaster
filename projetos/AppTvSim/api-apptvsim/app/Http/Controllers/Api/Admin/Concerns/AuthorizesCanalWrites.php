<?php

namespace App\Http\Controllers\Api\Admin\Concerns;

use App\Models\Canal;
use App\Models\User;
use Illuminate\Http\JsonResponse;

/**
 * Autorização de escrita por canal, compartilhada pelos controllers admin
 * que criam/editam conteúdo (AdminContentController, AdminSeasonController,
 * AdminEpisodeController, AdminShortsController) — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Admin restrito por canal.
 *
 * Os dois helpers devolvem `?JsonResponse`/`Canal|JsonResponse` (nunca
 * lançam exceção) pro controller repassar a resposta de erro diretamente,
 * no mesmo estilo já usado em CommunityController::hasActiveAdmin — sem
 * introduzir Policies/Gates novos numa base que não usa esse mecanismo em
 * nenhum outro lugar.
 */
trait AuthorizesCanalWrites
{
    /**
     * Resolve o canal informado (uuid) num endpoint de criação e garante que
     * o ator pode escrever nele. `canal` já passou pela validação de formato
     * na FormRequest — aqui resolve existência/atividade e autorização.
     */
    private function resolveCanalForWrite(string $canalUuid, User $user): Canal|JsonResponse
    {
        $canal = Canal::query()->where('uuid', $canalUuid)->where('is_active', true)->first();

        if ($canal === null) {
            return response()->json([
                'error' => ['code' => 'CANAL_NOT_FOUND', 'message' => 'Canal não encontrado ou inativo.', 'details' => null],
            ], 404);
        }

        if (! $canal->isWritableBy($user)) {
            return $this->canalWriteForbidden();
        }

        return $canal;
    }

    /**
     * Garante que o ator pode escrever no canal_id de um recurso já
     * existente (update/destroy/restore/...). Null = autorizado.
     */
    private function assertCanWriteToCanal(?int $canalId, User $user): ?JsonResponse
    {
        if ($canalId !== null && Canal::find($canalId)?->isWritableBy($user)) {
            return null;
        }

        return $this->canalWriteForbidden();
    }

    /**
     * Garante que o ator pode LER um recurso de um canal_id específico —
     * achado moderado da auditoria de multi-tenancy (2026-08-06): `index`
     * (listagem) já era escopado aos canais do ator, mas os endpoints de
     * detalhe (`show`/`preview`) resolviam o recurso só pelo uuid, sem
     * checar canal — qualquer admin autenticado lia detalhe de recurso de
     * canal alheio sabendo o uuid. `super_admin` sempre pode; `editor`/
     * `viewer` só se forem membros do canal via `admin_canal` (mesmo
     * critério de leitura já usado no `index` desses controllers). Null =
     * autorizado.
     */
    private function assertCanReadCanal(?int $canalId, User $user): ?JsonResponse
    {
        if ($user->isSuperAdmin()) {
            return null;
        }

        if ($canalId !== null && $user->canais()->where('canais.id', $canalId)->exists()) {
            return null;
        }

        // 404, não 403: não revela a um ator sem acesso que o recurso existe
        // em outro canal — mesma não-divulgação já adotada em Comunidades.
        return response()->json([
            'error' => ['code' => 'CANAL_NOT_FOUND', 'message' => 'Recurso não encontrado.', 'details' => null],
        ], 404);
    }

    private function canalWriteForbidden(): JsonResponse
    {
        return response()->json([
            'error' => [
                'code' => 'FORBIDDEN',
                'message' => 'Você não tem permissão de escrita neste canal.',
                'details' => null,
            ],
        ], 403);
    }
}
