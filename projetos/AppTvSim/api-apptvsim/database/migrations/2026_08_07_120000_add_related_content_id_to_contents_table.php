<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Liga um short ao conteúdo "completo" que ele é um recorte de (ex.: short
 * de uma cena de um filme -> filme) — usado pelo botão "Play" do rail do
 * Explorar no app. Opcional (nullable): a maioria dos shorts hoje não tem
 * um conteúdo relacionado e continuam existindo normalmente sem ele.
 *
 * nullOnDelete() em vez do restrictOnDelete() usado em canal_id: diferente
 * do canal (nunca pode ficar orfão), aqui o conteúdo relacionado é só uma
 * conveniência de navegação — se ele for apagado, o short continua válido,
 * só perde o vínculo.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->foreignId('related_content_id')
                ->nullable()
                ->after('feed_order')
                ->constrained('contents')
                ->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropConstrainedForeignId('related_content_id');
        });
    }
};
