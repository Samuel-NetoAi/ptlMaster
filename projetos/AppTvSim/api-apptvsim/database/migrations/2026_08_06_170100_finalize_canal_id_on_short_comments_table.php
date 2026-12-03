<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 2/2 do fix de `short_comments.canal_id` — ver
 * 2026_08_06_170000_add_and_backfill_canal_id_to_short_comments_table.php.
 * Backfill já rodou, então NOT NULL é seguro agora. FK usa restrictOnDelete
 * (mesmo padrão de contents/categories/etc.) — apagar um canal não deve
 * arrastar comentários silenciosamente.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('short_comments', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
            $table->index(['canal_id', 'content_id'], 'idx_short_comments_canal_content');
        });
    }

    public function down(): void
    {
        Schema::table('short_comments', function (Blueprint $table) {
            $table->dropIndex('idx_short_comments_canal_content');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });
    }
};
