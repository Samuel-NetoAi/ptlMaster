<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('video_interpolations', function (Blueprint $table) {
            $table->renameColumn('source_bunny_video_id', 'source_video_ref');
            $table->renameColumn('output_bunny_video_id', 'output_video_ref');
        });
    }

    public function down(): void
    {
        Schema::table('video_interpolations', function (Blueprint $table) {
            $table->renameColumn('source_video_ref', 'source_bunny_video_id');
            $table->renameColumn('output_video_ref', 'output_bunny_video_id');
        });
    }
};
