<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 2 do rollout de canal_id — ver
 * .specs/canais-multi-tenant-painel-inicial.md, linhas 46/223-233:
 * "communities, community_posts, linha_posts | Fase 2 | canal_id próprio
 * (social é por canal)". Mesmo padrão de 3 fases das tabelas core
 * (2026_07_27_130000/130001/130002): coluna nullable agora, backfill na
 * próxima migration, NOT NULL só depois disso.
 */
return new class extends Migration
{
    private const TABLES = [
        'communities',
        'community_posts',
        'linha_posts',
    ];

    public function up(): void
    {
        foreach (self::TABLES as $table) {
            Schema::table($table, function (Blueprint $blueprint) {
                $blueprint->foreignId('canal_id')->nullable()->after('id');
            });
        }
    }

    public function down(): void
    {
        foreach (self::TABLES as $table) {
            Schema::table($table, function (Blueprint $blueprint) {
                $blueprint->dropColumn('canal_id');
            });
        }
    }
};
