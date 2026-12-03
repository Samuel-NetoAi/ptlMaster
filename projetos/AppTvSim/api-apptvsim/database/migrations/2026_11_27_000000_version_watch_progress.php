<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('watch_progress', function (Blueprint $table) {
            $table->unsignedBigInteger('revision')->default(0);
            $table->uuid('last_operation_id')->nullable();
            $table->string('last_operation_hash', 64)->nullable();
            $table->timestamp('cleared_at')->nullable();
        });
    }

    public function down(): void
    {
        // Retirar revisões/tombstones reabilitaria escritas offline antigas.
        throw new RuntimeException('Progress revisions require a reviewed data migration before rollback.');
    }
};
