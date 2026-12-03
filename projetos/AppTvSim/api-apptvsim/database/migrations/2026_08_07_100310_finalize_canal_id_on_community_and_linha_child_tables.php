<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 2/2 do fix de canal_id nas tabelas filhas de comunidades/Linha — ver
 * 2026_08_07_100300_add_and_backfill_canal_id_to_community_and_linha_child_tables.
 * Backfill já rodou, NOT NULL é seguro agora. FK usa restrictOnDelete, mesmo
 * padrão de short_comments/contents/categories.
 */
return new class extends Migration
{
    private const TABLES = [
        'community_members' => ['fk' => 'community_id', 'index' => 'idx_community_members_canal_community'],
        'community_post_views' => ['fk' => 'community_post_id', 'index' => 'idx_community_post_views_canal_post'],
        'linha_comments' => ['fk' => 'linha_post_id', 'index' => 'idx_linha_comments_canal_post'],
        'linha_comment_reports' => ['fk' => 'linha_post_id', 'index' => 'idx_linha_comment_reports_canal_post'],
        'linha_post_likes' => ['fk' => 'linha_post_id', 'index' => 'idx_linha_post_likes_canal_post'],
        'linha_comment_likes' => ['fk' => 'linha_comment_id', 'index' => 'idx_linha_comment_likes_canal_comment'],
    ];

    public function up(): void
    {
        foreach (self::TABLES as $table => $meta) {
            Schema::table($table, function (Blueprint $blueprint) use ($meta) {
                $blueprint->foreignId('canal_id')->nullable(false)->change();
                $blueprint->foreign('canal_id')->references('id')->on('canais')->restrictOnDelete();
                $blueprint->index(['canal_id', $meta['fk']], $meta['index']);
            });
        }
    }

    public function down(): void
    {
        foreach (self::TABLES as $table => $meta) {
            Schema::table($table, function (Blueprint $blueprint) use ($meta) {
                $blueprint->dropIndex($meta['index']);
                $blueprint->dropForeign(['canal_id']);
                $blueprint->foreignId('canal_id')->nullable()->change();
            });
        }
    }
};
