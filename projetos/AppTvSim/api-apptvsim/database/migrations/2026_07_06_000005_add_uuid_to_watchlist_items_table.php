<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->uuid('uuid')->nullable()->after('id');
        });

        // openapi.yaml já documenta WatchlistEntry.id como uuid — a API só
        // nunca chegou a expor um id auto-increment. Backfill necessário antes
        // de tornar a coluna NOT NULL + unique.
        DB::table('watchlist_items')
            ->whereNull('uuid')
            ->orderBy('id')
            ->each(function ($row) {
                DB::table('watchlist_items')
                    ->where('id', $row->id)
                    ->update(['uuid' => (string) Str::uuid()]);
            });

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->uuid('uuid')->nullable(false)->unique()->change();
        });
    }

    public function down(): void
    {
        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->dropUnique(['uuid']);
            $table->dropColumn('uuid');
        });
    }
};
