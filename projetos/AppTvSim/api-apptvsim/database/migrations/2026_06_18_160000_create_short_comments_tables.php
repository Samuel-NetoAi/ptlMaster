<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('short_comments', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('content_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('parent_id')->nullable()->constrained('short_comments')->cascadeOnDelete();
            $table->text('body');
            $table->timestamps();

            $table->index(['content_id', 'parent_id']);
        });

        Schema::create('short_comment_likes', function (Blueprint $table) {
            $table->id();
            $table->foreignId('short_comment_id')->constrained('short_comments')->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->timestamps();

            $table->unique(['short_comment_id', 'user_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('short_comment_likes');
        Schema::dropIfExists('short_comments');
    }
};
