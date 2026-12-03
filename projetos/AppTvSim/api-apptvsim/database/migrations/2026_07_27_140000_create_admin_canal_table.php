<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Pivot que define em quais canais um admin `editor` pode escrever — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Admin restrito por canal.
 * `super_admin` ignora esta tabela (bypass); `viewer` é sempre read-only
 * independente dela (já bloqueado pelo middleware `admin:super_admin,editor`
 * nas rotas de escrita).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('admin_canal', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('canal_id')->constrained('canais')->cascadeOnDelete();
            $table->timestamps();

            $table->unique(['user_id', 'canal_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('admin_canal');
    }
};
