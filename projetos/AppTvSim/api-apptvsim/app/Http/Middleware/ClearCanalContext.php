<?php

namespace App\Http\Middleware;

use App\Support\CanalContext;
use Closure;
use Illuminate\Http\Request;

/**
 * Garante que rotas admin nunca operam dentro de um canal — admin é
 * cross-canal por design, nunca vincula CanalContext, sempre passa canal_id
 * explícito (ver .specs/canais-multi-tenant-painel-inicial.md, §Admin
 * restrito por canal). Em produção isso já é implícito (resolve.canal nunca
 * roda em rota admin), mas essa limpeza explícita é defesa em profundidade —
 * sem ela, cada controller admin precisaria lembrar de bypassar CanalScope
 * em toda query de Content/Season/Episode, e esquecer um único call site
 * vaza o filtro errado. Um ponto de estrangulamento só, em vez de N.
 */
class ClearCanalContext
{
    public function __construct(private readonly CanalContext $context) {}

    public function handle(Request $request, Closure $next)
    {
        $this->context->clear();

        return $next($request);
    }
}
