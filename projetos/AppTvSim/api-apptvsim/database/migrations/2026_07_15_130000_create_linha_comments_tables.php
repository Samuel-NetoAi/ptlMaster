<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('linha_comments', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('linha_post_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            // Sem cascadeOnDelete pra respostas: apagar o comentário-pai vira
            // soft delete (deleted_at), então o cascade nunca dispara e as
            // respostas de outros usuários continuam intactas (mesmo
            // fix da auditoria #10 já aplicado em short_comments).
            $table->foreignId('parent_id')->nullable()->constrained('linha_comments')->cascadeOnDelete();
            $table->text('body');
            $table->softDeletes();
            $table->timestamps();

            $table->index(['linha_post_id', 'parent_id']);
        });

        Schema::create('linha_comment_likes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('linha_comment_id')->constrained('linha_comments')->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->timestamps();

            $table->unique(['linha_comment_id', 'user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('linha_comment_likes');
        Schema::dropIfExists('linha_comments');
    }
};
