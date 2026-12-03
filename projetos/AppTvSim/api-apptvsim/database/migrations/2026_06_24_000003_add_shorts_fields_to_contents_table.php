<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->json('hashtags')->nullable()->after('cast');
            $table->string('creator')->nullable()->after('hashtags');
            // feed_order: posição manual no feed. NULLs nunca ocorrem em prática
            // (auto-atribuído no create). Índice cobre a query do feed público.
            $table->unsignedInteger('feed_order')->nullable()->after('creator');
            $table->index(['type', 'feed_order', 'id'], 'idx_contents_shorts_feed');
        });

        // Backfill: dá feed_order sequencial a todos os shorts existentes
        $position = 1;
        DB::table('contents')
            ->where('type', 'short')
            ->orderBy('id')
            ->each(function ($row) use (&$position) {
                DB::table('contents')
                    ->where('id', $row->id)
                    ->update(['feed_order' => $position * 10]);
                $position++;
            });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex('idx_contents_shorts_feed');
            $table->dropColumn(['hashtags', 'creator', 'feed_order']);
        });
    }
};
