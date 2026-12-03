<?php

namespace App\Support;

use App\Models\Canal;

/**
 * Holder request-scoped do canal ativo — a "fonte da verdade" que
 * ResolveCanal preenche e CanalScope/BelongsToCanal leem. Registrado como
 * singleton (AppServiceProvider::register), portanto vive por request em
 * ambiente PHP-FPM/artisan serve padrão (sem Octane/worker persistente
 * neste projeto).
 */
class CanalContext
{
    private ?Canal $canal = null;

    public function set(Canal $canal): void
    {
        $this->canal = $canal;
    }

    public function clear(): void
    {
        $this->canal = null;
    }

    public function has(): bool
    {
        return $this->canal !== null;
    }

    public function get(): ?Canal
    {
        return $this->canal;
    }

    public function id(): ?int
    {
        return $this->canal?->id;
    }
}
