<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('category_content', function (Blueprint $table) {
            // Substitui o índice (category_id, display_order) por uma versão
            // que também cobre o tiebreaker (content_id) usado no ORDER BY —
            // o índice de 2 colunas fica redundante (prefixo do novo).
            $table->dropIndex(['category_id', 'display_order']);
            $table->index(['category_id', 'display_order', 'content_id'], 'idx_category_content_order');
        });
    }

    public function down(): void
    {
        Schema::table('category_content', function (Blueprint $table) {
            $table->dropIndex('idx_category_content_order');
            $table->index(['category_id', 'display_order']);
        });
    }
};
