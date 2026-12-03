<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('canal_theme_versions', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('canal_id')->constrained('canais')->cascadeOnDelete();
            $table->unsignedInteger('version');
            $table->enum('status', ['draft', 'published', 'archived'])->default('draft');
            $table->enum('source', ['template', 'generated', 'manual'])->default('template');
            $table->string('representative_color', 7)->nullable();
            $table->string('primary', 7);
            $table->string('secondary', 7);
            $table->string('background', 7);
            $table->string('surface', 7);
            $table->string('text_primary', 7);
            $table->string('text_secondary', 7);
            $table->string('border', 7);
            $table->string('on_primary', 7);
            $table->string('indicator', 7);
            $table->json('layout');
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('published_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('published_at')->nullable();
            $table->timestamps();

            $table->unique(['canal_id', 'version']);
            $table->index(['canal_id', 'status', 'version']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('canal_theme_versions');
    }
};
