<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 3/3 do rollout de canal_id em communities/community_posts/linha_posts
 * — backfill (fase 2) já rodou, NOT NULL é seguro agora. FK usa
 * restrictOnDelete (mesmo padrão de contents/categories/short_comments):
 * apagar um canal não deve arrastar comunidades/posts silenciosamente.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('communities', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
            $table->index(['canal_id', 'visibility'], 'idx_communities_canal_visibility');
        });

        Schema::table('community_posts', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
            $table->index(['canal_id', 'created_at'], 'idx_community_posts_canal_created');
        });

        Schema::table('linha_posts', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable(false)->change();
            $table->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
            $table->index(['canal_id', 'created_at'], 'idx_linha_posts_canal_created');
        });
    }

    public function down(): void
    {
        Schema::table('communities', function (Blueprint $table) {
            $table->dropIndex('idx_communities_canal_visibility');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });

        Schema::table('community_posts', function (Blueprint $table) {
            $table->dropIndex('idx_community_posts_canal_created');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });

        Schema::table('linha_posts', function (Blueprint $table) {
            $table->dropIndex('idx_linha_posts_canal_created');
            $table->dropForeign(['canal_id']);
            $table->foreignId('canal_id')->nullable()->change();
        });
    }
};
