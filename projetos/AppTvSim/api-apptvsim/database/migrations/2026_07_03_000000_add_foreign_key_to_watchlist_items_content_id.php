<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // content_id nunca teve FK — remove linhas órfãs (uuid que não existe mais
        // em contents) antes de aplicar a constraint. Mesmo critério que o app já
        // usa hoje em runtime (WatchlistController filtra content === null).
        DB::table('watchlist_items')
            ->whereNotIn('content_id', DB::table('contents')->select('uuid'))
            ->delete();

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->char('content_id', 36)->change();
        });

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->foreign('content_id')->references('uuid')->on('contents')->cascadeOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->dropForeign(['content_id']);
        });

        Schema::table('watchlist_items', function (Blueprint $table) {
            $table->string('content_id')->change();
        });
    }
};
