<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('video_interpolations', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->enum('target_type', ['content', 'episode']);
            $table->unsignedBigInteger('target_id');
            $table->string('source_bunny_video_id');
            $table->string('output_bunny_video_id')->nullable();
            $table->enum('engine', ['ffmpeg_mci'])->default('ffmpeg_mci');
            $table->unsignedTinyInteger('multiplier')->default(2);
            $table->unsignedSmallInteger('target_fps');
            $table->enum('status', [
                'queued', 'processing', 'uploading', 'transcoding',
                'ready', 'failed', 'canceled',
            ])->default('queued');
            $table->decimal('progress', 5, 2)->default(0);
            $table->unsignedSmallInteger('attempt')->default(0);
            $table->string('error_code')->nullable();
            $table->text('error_message')->nullable();
            $table->string('processing_node')->nullable();
            $table->string('config_version')->default('ffmpeg-mci-v1');
            $table->json('source_metadata')->nullable();
            $table->json('output_metadata')->nullable();
            $table->timestamp('started_at')->nullable();
            $table->timestamp('finished_at')->nullable();
            $table->timestamps();

            $table->index(['target_type', 'target_id', 'status'], 'video_interp_target_status_idx');
            $table->index(['status', 'updated_at'], 'video_interp_monitor_idx');
            $table->unique(
                ['target_type', 'target_id', 'source_bunny_video_id', 'engine', 'target_fps'],
                'video_interp_idempotency_unique'
            );
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('video_interpolations');
    }
};
