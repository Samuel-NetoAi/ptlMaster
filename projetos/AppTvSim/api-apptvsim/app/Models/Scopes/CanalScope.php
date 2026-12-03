<?php

namespace App\Models\Scopes;

use App\Support\CanalContext;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Scope;

/**
 * Fail-safe contra vazamento cross-canal: se há um canal no contexto da
 * request, toda query do model escopado é automaticamente filtrada por ele
 * — esquecer um `where` explícito não vaza porque o scope já está aqui.
 *
 * Fora de request (admin, jobs, seeders, testes de unidade sem contexto
 * setado) é no-op de propósito — ver BelongsToCanal e
 * .specs/canais-multi-tenant-painel-inicial.md, §Modelo de tenancy.
 */
class CanalScope implements Scope
{
    public function apply(Builder $builder, Model $model): void
    {
        $context = app(CanalContext::class);

        if ($context->has()) {
            $builder->where($model->qualifyColumn('canal_id'), $context->id());
        }
    }
}
