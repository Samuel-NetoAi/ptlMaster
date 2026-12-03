<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('category_content', function (Blueprint $table) {
            $table->foreignId('category_id')->constrained()->cascadeOnDelete();
            $table->foreignId('content_id')->constrained()->cascadeOnDelete();
            $table->unsignedInteger('display_order')->default(0);

            $table->primary(['category_id', 'content_id']);
            $table->index(['category_id', 'display_order']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('category_content');
    }
};
