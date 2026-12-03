<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('contents', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->string('title');
            $table->enum('type', ['movie', 'series', 'doc', 'short', 'miniseries']);
            $table->text('synopsis')->nullable();
            $table->string('thumbnail_url', 500)->nullable();
            $table->string('banner_url', 500)->nullable();
            $table->unsignedSmallInteger('release_year');
            $table->unsignedSmallInteger('duration_minutes')->nullable();
            $table->string('rating', 4)->nullable();
            $table->boolean('is_premium')->default(false);
            $table->string('bunny_video_id')->nullable();
            $table->timestamps();

            $table->index('type');
            $table->index('is_premium');
            $table->index('release_year');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('contents');
    }
};
