<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Backfill sequencial para qualquer linha ainda sem feed_order (ex.:
        // Shorts importados antes da correção do comando, que não
        // atribuía feed_order) — mesmo critério da migration original que
        // introduziu a coluna. Necessário antes de tornar a coluna NOT NULL.
        $maxFeedOrder = (int) (DB::table('contents')->max('feed_order') ?? 0);
        $position = 1;

        DB::table('contents')
            ->whereNull('feed_order')
            ->orderBy('id')
            ->each(function ($row) use (&$position, $maxFeedOrder) {
                DB::table('contents')
                    ->where('id', $row->id)
                    ->update(['feed_order' => $maxFeedOrder + ($position * 10)]);
                $position++;
            });

        Schema::table('contents', function (Blueprint $table) {
            $table->unsignedInteger('feed_order')->default(2147483647)->nullable(false)->change();
        });
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->unsignedInteger('feed_order')->nullable()->default(null)->change();
        });
    }
};
