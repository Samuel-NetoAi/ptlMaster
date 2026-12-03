<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Fase 2 do rollout de canal_id — tabelas filhas de comunidades/Linha (ver
 * .specs/canais-multi-tenant-painel-inicial.md, linhas 46/223-233:
 * "short_comments, short_likes, linha_comments*, community_members | Fase 2
 * | herdam canal pelo FK pai"). Mesmo padrão de
 * 2026_08_06_170000_add_and_backfill_canal_id_to_short_comments_table:
 * canal_id denormalizado do pai, backfill por chunk (nunca UPDATE...JOIN,
 * não portável pro SQLite da suíte de testes).
 *
 * community_members herda de communities; community_post_views herda de
 * community_posts; linha_comments/linha_comment_reports/linha_post_likes
 * herdam de linha_posts; linha_comment_likes herda de linha_comments (2
 * saltos) — por isso seu backfill roda por último nesta migration, depois
 * de linha_comments já ter sido preenchida logo acima.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('community_members', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });
        Schema::table('community_post_views', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });
        Schema::table('linha_comments', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });
        Schema::table('linha_comment_reports', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });
        Schema::table('linha_post_likes', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });
        Schema::table('linha_comment_likes', function (Blueprint $table) {
            $table->foreignId('canal_id')->nullable()->after('id');
        });

        DB::table('communities')->select('id', 'canal_id')->orderBy('id')->chunk(500, function ($communities) {
            foreach ($communities as $community) {
                DB::table('community_members')
                    ->where('community_id', $community->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $community->canal_id]);
            }
        });

        DB::table('community_posts')->select('id', 'canal_id')->orderBy('id')->chunk(500, function ($posts) {
            foreach ($posts as $post) {
                DB::table('community_post_views')
                    ->where('community_post_id', $post->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $post->canal_id]);
            }
        });

        DB::table('linha_posts')->select('id', 'canal_id')->orderBy('id')->chunk(500, function ($linhaPosts) {
            foreach ($linhaPosts as $linhaPost) {
                DB::table('linha_comments')
                    ->where('linha_post_id', $linhaPost->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $linhaPost->canal_id]);

                DB::table('linha_comment_reports')
                    ->where('linha_post_id', $linhaPost->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $linhaPost->canal_id]);

                DB::table('linha_post_likes')
                    ->where('linha_post_id', $linhaPost->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $linhaPost->canal_id]);
            }
        });

        // linha_comments já tem canal_id preenchido pelo passo acima —
        // linha_comment_likes herda dele, não diretamente de linha_posts.
        DB::table('linha_comments')->select('id', 'canal_id')->orderBy('id')->chunk(500, function ($comments) {
            foreach ($comments as $comment) {
                DB::table('linha_comment_likes')
                    ->where('linha_comment_id', $comment->id)
                    ->whereNull('canal_id')
                    ->update(['canal_id' => $comment->canal_id]);
            }
        });
    }

    public function down(): void
    {
        foreach ([
            'community_members',
            'community_post_views',
            'linha_comments',
            'linha_comment_reports',
            'linha_post_likes',
            'linha_comment_likes',
        ] as $table) {
            Schema::table($table, function (Blueprint $blueprint) {
                $blueprint->dropColumn('canal_id');
            });
        }
    }
};
