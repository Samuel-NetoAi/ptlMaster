<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('content_views', function (Blueprint $table) {
            $table->id();
            $table->foreignId('content_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->date('view_date');
            $table->timestamp('viewed_at');

            // Um único view por usuário por conteúdo por dia
            $table->unique(['content_id', 'user_id', 'view_date'], 'uq_content_user_day');

            // Queries de trending e top-content
            $table->index(['content_id', 'view_date'], 'idx_cv_content_date');
            // Queries de DAU / MAU
            $table->index(['user_id', 'view_date'], 'idx_cv_user_date');
            // Queries de novos cadastros e contagens por período
            $table->index('view_date', 'idx_cv_date');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('content_views');
    }
};
