<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->foreignId('creator_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->index(['creator_user_id', 'type', 'is_published'], 'contents_creator_shorts');
        });
        Schema::create('creator_followers', function (Blueprint $table) {
            $table->id();
            $table->foreignId('creator_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('follower_id')->constrained('users')->cascadeOnDelete();
            $table->timestamps();
            $table->unique(['creator_id', 'follower_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('creator_followers');
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex('contents_creator_shorts');
            $table->dropConstrainedForeignId('creator_user_id');
        });
    }
};
