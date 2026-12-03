<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Coluna própria (não `deleted_at`) de propósito — NÃO é o soft delete
        // do Eloquent. Adicionar a trait SoftDeletes ao model User faria
        // `$user->delete()` deixar de disparar as constraints reais de FK
        // (ON DELETE SET NULL/CASCADE em community_members, communities etc,
        // ver CommunityTest), já que a linha nunca seria removida de fato.
        // Esta coluna é só um marcador manual setado em
        // UserSettingsController::destroyAccount().
        Schema::table('users', function (Blueprint $table) {
            $table->timestamp('account_deleted_at')->nullable()->after('banned_reason');
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropColumn('account_deleted_at');
        });
    }
};
