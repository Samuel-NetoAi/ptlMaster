<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Segurança do Explorar: o usuário diz se tem ou não interesse num Short e
 * pode denunciá-lo. Ambas escopadas por canal (BelongsToCanal + índice
 * começando por canal_id + config/tenancy.php).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('short_feedback', function (Blueprint $table) {
            $table->id();
            $table->foreignId('canal_id')->constrained('canais')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('content_id')->constrained('contents')->cascadeOnDelete();
            $table->string('interest'); // interested | not_interested
            // Só em not_interested: topic (o conteúdo/assunto), program (o
            // programa vinculado) ou video (não disse — sinal fraco).
            $table->string('reason')->nullable();
            // Texto opcional: o que a pessoa não curtiu no conteúdo, com as
            // palavras dela. Usado para rebaixar Shorts parecidos e para
            // leitura da equipe.
            $table->string('note', 280)->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'content_id']); // 1 opinião por usuário por Short
            $table->index(['canal_id', 'user_id', 'interest']);
        });

        Schema::create('short_reports', function (Blueprint $table) {
            $table->id();
            $table->foreignId('canal_id')->constrained('canais')->restrictOnDelete();
            $table->foreignId('reporter_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('content_id')->constrained('contents')->cascadeOnDelete();
            $table->string('reason'); // spam | offensive | misleading | inappropriate | other
            $table->string('status')->default('pending'); // pending | reviewed | dismissed
            $table->timestamps();

            $table->unique(['reporter_id', 'content_id']); // 1 denúncia por usuário por Short
            $table->index(['canal_id', 'status', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('short_reports');
        Schema::dropIfExists('short_feedback');
    }
};
