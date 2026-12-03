<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * "Canais como objetos" — substitui as listas hardcoded do launcher no
 * Flutter (_approvedLauncherCanalSlugs, bundledPartnerLaunchers) por um
 * critério real de dado: um canal só aparece pro usuário final quando um
 * super_admin liga esta coluna deliberadamente (não basta is_active +
 * visibility=public nem ter tema publicado — são pré-requisitos, não o
 * gatilho em si).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('canais', function (Blueprint $table) {
            $table->boolean('featured_in_launcher')->default(false)->after('is_active');

            $table->dropIndex(['is_active', 'visibility', 'display_order']);
            $table->index(['is_active', 'visibility', 'featured_in_launcher', 'display_order'], 'idx_canais_launcher_filter');
        });

        // Backfill: estes 3 canais já aparecem hoje pro usuário via lista
        // hardcoded no Flutter (_approvedLauncherCanalSlugs/
        // bundledPartnerLaunchers) — sem isso, o dia em que o launcher virar
        // dinâmico (Fase 6 do plano) os esconderia todos até alguém religar
        // manualmente. Rosa Stream fica de fora de propósito: ainda não é
        // um canal real (achado #3 do inventário).
        DB::table('canais')
            ->whereIn('slug', ['tv-sim-brasil', 'grupo-rhsim', 'str6aming'])
            ->update(['featured_in_launcher' => true]);
    }

    public function down(): void
    {
        Schema::table('canais', function (Blueprint $table) {
            $table->dropIndex('idx_canais_launcher_filter');
            $table->index(['is_active', 'visibility', 'display_order']);
            $table->dropColumn('featured_in_launcher');
        });
    }
};
