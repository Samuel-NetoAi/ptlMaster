<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 3/3 do rollout de canal_id — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Backend — migrations e
 * dados. Backfill (fase 2) já rodou, então NOT NULL é seguro agora.
 *
 * FK usa restrictOnDelete (não cascade): um canal é fronteira de tenant, não
 * dado descartável — apagar um canal por engano não deve arrastar consigo
 * todo o catálogo associado. Índices de contents/categories reprefixados
 * com canal_id (spec §Arquitetura escalável); seasons/episodes/content_views
 * ficam só com o índice automático da FK — as queries nessas tabelas sempre
 * passam por content_id/season_id, que já são bem seletivos.
 */
return new class extends Migration
{
    private const SIMPLE_TABLES = [
        'seasons',
        'episodes',
        'content_views',
    ];

    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();

            $table->dropIndex('idx_contents_catalog');
            $table->dropIndex('idx_contents_short_feed');
            $table->index(['canal_id', 'is_published', 'type', 'release_year'], 'idx_contents_catalog');
            $table->index(['canal_id', 'type', 'release_year', 'id'], 'idx_contents_short_feed');
        });

        Schema::table('categories', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();

            $table->dropIndex(['is_active', 'display_order']);
            $table->index(['canal_id', 'is_active', 'display_order'], 'idx_categories_canal_active_order');
        });

        Schema::table('watch_progress', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();

            $table->index(['canal_id', 'user_id', 'last_watched_at'], 'idx_watch_progress_canal_user');
        });

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();

            $table->index(['canal_id', 'user_id', 'id'], 'idx_watchlist_items_canal_user');
        });

        foreach (self::SIMPLE_TABLES as $tableName) {
            Schema::table($tableName, function (Blueprint $table) {
                $table->foreignId('canal_id')->nullable(false)->change();
                $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
            });
        }
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex('idx_contents_catalog');
            $table->dropIndex('idx_contents_short_feed');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
            $table->index(['is_published', 'type', 'release_year'], 'idx_contents_catalog');
            $table->index(['type', 'release_year', 'id'], 'idx_contents_short_feed');
        });

        Schema::table('categories', function (Blueprint $table) {
            $table->dropIndex('idx_categories_canal_active_order');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
            $table->index(['is_active', 'display_order']);
        });

        Schema::table('watch_progress', function (Blueprint $table) {
            $table->dropIndex('idx_watch_progress_canal_user');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->dropIndex('idx_watchlist_items_canal_user');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });

        foreach (self::SIMPLE_TABLES as $tableName) {
            Schema::table($tableName, function (Blueprint $table) {
                $table->dropForeign(['canal_id']);
                $table->foreignId('canal_id')->nullable()->change();
            });
        }
    }
};
