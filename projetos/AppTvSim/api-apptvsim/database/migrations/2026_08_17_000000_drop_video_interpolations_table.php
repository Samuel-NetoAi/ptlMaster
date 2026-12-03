<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::dropIfExists('video_interpolations');
    }

    /**
     * Não reversível de propósito: o recurso "Movimento suave" foi
     * descontinuado (nunca funcionou de ponta a ponta em produção — ver
     * histórico do CLAUDE.md) e não há plano de reativá-lo.
     */
    public function down(): void {}
};
