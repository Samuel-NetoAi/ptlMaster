<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 1/3 do rollout de canal_id (backfill seguro — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Backend — migrations e
 * dados): coluna NULLABLE, sem FK ainda. Há conteúdo em produção; tornar a
 * coluna NOT NULL nesta mesma migration quebraria toda linha existente.
 * Fase 2 faz o backfill; Fase 3 torna NOT NULL + adiciona a FK + índices.
 */
return new class extends Migration
{
    private const TABLES = [
        'contents',
        'categories',
        'seasons',
        'episodes',
        'watch_progress',
        'watchlist_items',
        'content_views',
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
