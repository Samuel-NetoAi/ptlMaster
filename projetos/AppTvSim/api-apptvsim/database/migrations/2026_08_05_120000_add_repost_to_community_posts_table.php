<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('community_posts', function (Blueprint $table) {
            // Repost de short: nullable pra não afetar posts nativos
            // (body/media_url). restrictOnDelete (não cascade) porque Content
            // é sempre soft delete hoje — se um forceDelete() for adicionado no
            // futuro, isso vira erro de FK explícito em vez de apagar histórico
            // de comunidade silenciosamente.
            $table->foreignId('content_id')->nullable()->after('user_id')
                ->constrained()->restrictOnDelete();

            // Um repost "vivo" por (comunidade, usuário, short). content_id
            // NULL (posts nativos) não colide entre si — MySQL/SQLite excluem
            // NULL da checagem de unicidade.
            $table->unique(['community_id', 'user_id', 'content_id'], 'uq_cp_repost_toggle');

            // "O usuário já repostou este short (em qualquer comunidade)?" —
            // usado pelo fan-out de toggle e pra hidratar `reposted` no feed
            // de shorts.
            $table->index(['user_id', 'content_id'], 'idx_cp_user_content');
        });
    }

    public function down(): void
    {
        Schema::table('community_posts', function (Blueprint $table) {
            $table->dropUnique('uq_cp_repost_toggle');
            $table->dropIndex('idx_cp_user_content');
            $table->dropConstrainedForeignId('content_id');
        });
    }
};
