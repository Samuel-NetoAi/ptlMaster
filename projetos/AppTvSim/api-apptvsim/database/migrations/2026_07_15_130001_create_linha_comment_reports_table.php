<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('linha_comment_reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('reporter_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('comment_id')->constrained('linha_comments')->cascadeOnDelete();
            // linha_post_id permite revisor acessar o post diretamente.
            $table->foreignId('linha_post_id')->constrained('linha_posts')->cascadeOnDelete();
            $table->text('reason');
            $table->string('status')->default('pending'); // pending | reviewed | dismissed

            $table->timestamps();

            $table->unique(['reporter_id', 'comment_id']); // 1 denúncia por usuário por comentário
            $table->index(['status', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('linha_comment_reports');
    }
};
