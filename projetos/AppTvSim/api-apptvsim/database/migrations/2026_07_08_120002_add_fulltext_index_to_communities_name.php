<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // FULLTEXT não existe no SQLite (usado pelos testes) — mesmo motivo
        // da migration equivalente em contents.title (2026_07_06_000003).
        if (Schema::getConnection()->getDriverName() !== 'mysql') {
            return;
        }

        Schema::table('communities', function (Blueprint $table) {
            $table->fullText('name');
        });
    }

    public function down(): void
    {
        if (Schema::getConnection()->getDriverName() !== 'mysql') {
            return;
        }

        Schema::table('communities', function (Blueprint $table) {
            $table->dropFullText(['name']);
        });
    }
};
