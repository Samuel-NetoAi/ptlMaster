<?php

namespace App\Models\Concerns;

use App\Models\Canal;
use App\Models\Scopes\CanalScope;
use App\Support\CanalContext;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * "Jeito certo" de escopar um model por canal — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Arquitetura escalável.
 *
 * Registra o CanalScope global e, na criação, preenche `canal_id` a partir
 * do CanalContext quando ainda vazio. Modelos sem parent (ex.: Content
 * criado via admin) ou com parent explícito (ex.: Season herdando de
 * Content) definem `canal_id` por conta própria antes deste hook rodar —
 * ele só entra quando o valor segue vazio, então nunca sobrescreve uma
 * atribuição explícita.
 *
 * `canal_id` nunca fica em $fillable dos models que usam este trait —
 * mass-assignment não deve poder mover um registro pra outro canal.
 */
trait BelongsToCanal
{
    public static function bootBelongsToCanal(): void
    {
        static::addGlobalScope(new CanalScope);

        static::creating(function ($model) {
            if (empty($model->canal_id)) {
                $context = app(CanalContext::class);

                if ($context->has()) {
                    $model->canal_id = $context->id();
                }
            }
        });
    }

    public function canal(): BelongsTo
    {
        return $this->belongsTo(Canal::class);
    }
}
