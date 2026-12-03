<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Data em que o conteúdo foi publicado pela primeira vez — base de
 * "Títulos adicionados recentemente" na Busca. Escopado por canal como o
 * resto de `contents`; o índice começa por canal_id (consulta sempre filtra
 * pelo canal do header X-Canal).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->timestamp('published_at')->nullable()->after('is_published');
            $table->index(['canal_id', 'published_at']);
        });

        // Catálogo já publicado: a melhor aproximação disponível é a data em
        // que o registro foi criado.
        DB::table('contents')
            ->where('is_published', true)
            ->whereNull('published_at')
            ->update(['published_at' => DB::raw('created_at')]);
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex(['canal_id', 'published_at']);
            $table->dropColumn('published_at');
        });
    }
};
