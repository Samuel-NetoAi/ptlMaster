<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            // Cobre o filtro real do catálogo público: toda query de Content passa
            // por PublishedScope (is_published=true); filteredIndex() (por tipo) e
            // trending()/newReleases() (por release_year) são as rotas mais
            // acessadas da home. Índices single-column existentes (type,
            // is_published, release_year isolados) obrigam o otimizador a escolher
            // só um; este cobre o filtro combinado sem precisar dos outros três.
            $table->index(['is_published', 'type', 'release_year'], 'idx_contents_catalog');
        });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex('idx_contents_catalog');
        });
    }
};
