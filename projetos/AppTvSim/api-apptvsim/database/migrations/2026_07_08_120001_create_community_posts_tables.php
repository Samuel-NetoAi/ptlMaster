<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('community_posts', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('community_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->text('body')->nullable();
            $table->string('media_url', 500)->nullable();
            $table->enum('media_type', ['image', 'video'])->nullable();
            $table->softDeletes();
            $table->timestamps();

            $table->index(['community_id', 'created_at'], 'idx_cp_community_linha');
        });

        Schema::create('community_post_views', function (Blueprint $table) {
            $table->id();
            $table->foreignId('community_post_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->date('view_date');
            $table->timestamp('viewed_at');

            $table->unique(['community_post_id', 'user_id', 'view_date'], 'uq_cpv_post_user_day');
            $table->index(['community_post_id', 'view_date'], 'idx_cpv_post_date');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('community_post_views');
        Schema::dropIfExists('community_posts');
    }
};
