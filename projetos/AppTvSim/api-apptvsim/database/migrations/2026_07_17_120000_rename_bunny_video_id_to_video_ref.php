<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->renameColumn('bunny_video_id', 'video_ref');
        });

        Schema::table('episodes', function (Blueprint $table) {
            $table->renameColumn('bunny_video_id', 'video_ref');
        });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->renameColumn('video_ref', 'bunny_video_id');
        });

        Schema::table('episodes', function (Blueprint $table) {
            $table->renameColumn('video_ref', 'bunny_video_id');
        });
    }
};
