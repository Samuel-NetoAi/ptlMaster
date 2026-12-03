<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // #10 da auditoria: parent_id tem cascadeOnDelete — apagar um
        // comentário-pai hard-delete destruía as respostas de outros usuários
        // junto. Com soft delete, a linha do pai só fica com deleted_at
        // preenchido (UPDATE, não DELETE), então o cascade nunca dispara e as
        // respostas continuam intactas.
        Schema::table('short_comments', function (Blueprint $table) {
            $table->softDeletes();
        });
    }

    public function down(): void
    {
        Schema::table('short_comments', function (Blueprint $table) {
            $table->dropSoftDeletes();
        });
    }
};
