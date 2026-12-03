<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('seasons', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('content_id')->constrained()->cascadeOnDelete();
            $table->string('title');
            $table->unsignedSmallInteger('release_year');
            $table->unsignedInteger('display_order')->default(0);
            $table->timestamps();

            $table->index(['content_id', 'display_order']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('seasons');
    }
};
