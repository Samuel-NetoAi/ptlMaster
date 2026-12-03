<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::create('short_comment_reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('reporter_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('comment_id')->constrained('short_comments')->cascadeOnDelete();
            // content_id permite revisor acessar o short diretamente
            $table->foreignId('content_id')->constrained('contents')->cascadeOnDelete();
            $table->text('reason');
            $table->string('status')->default('pending'); // pending | reviewed | dismissed
            $table->timestamps();

            $table->unique(['reporter_id', 'comment_id']); // 1 denúncia por usuário por comentário
            $table->index(['status', 'created_at']);
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('short_comment_reports');
    }
};
