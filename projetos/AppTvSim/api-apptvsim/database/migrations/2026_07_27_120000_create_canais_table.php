<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('canais', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->string('slug', 60)->unique();
            $table->string('name', 120);
            $table->string('logo_url', 500);
            $table->string('header_logo_url', 500)->nullable();
            $table->string('color', 7);
            $table->string('tagline', 160)->nullable();
            // v1 só usa 'public' — 'private' fica reservado pra quando o
            // acesso a canal privado for desenhado (ver .specs/).
            $table->enum('visibility', ['public', 'private'])->default('public');
            $table->unsignedInteger('display_order')->default(0);
            $table->boolean('is_active')->default(true);
            $table->timestamps();

            // Cobre exatamente o filtro de GET /api/canais (is_active +
            // visibility, ordenado por display_order).
            $table->index(['is_active', 'visibility', 'display_order']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('canais');
    }
};
