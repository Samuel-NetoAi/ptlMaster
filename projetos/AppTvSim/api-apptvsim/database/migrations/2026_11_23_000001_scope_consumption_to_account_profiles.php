<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    private const TABLES = ['watch_progress' => 'user_id', 'watchlist_items' => 'user_id', 'short_feedback' => 'user_id', 'short_reports' => 'reporter_id'];

    public function up(): void
    {
        foreach (self::TABLES as $table => $owner) {
            Schema::table($table, function (Blueprint $blueprint) use ($owner) {
                $blueprint->foreignId('profile_id')->nullable()->constrained('account_profiles')->cascadeOnDelete();
                $blueprint->index($owner, $blueprint->getTable().'_profile_owner');
                $blueprint->dropUnique([$owner, 'content_id']);
                $blueprint->unique([$owner, 'profile_id', 'content_id'], $blueprint->getTable().'_profile_content_unique');
            });
        }
        $this->backfillExistingConsumption();
    }

    public function backfillExistingConsumption(): void
    {
        foreach (self::TABLES as $table => $owner) {
            DB::table('account_profiles')->where('primary_slot', 1)->orderBy('id')->chunkById(200, function ($profiles) use ($table, $owner) {
                foreach ($profiles as $profile) {
                    DB::table($table)->where($owner, $profile->user_id)->whereNull('profile_id')->update(['profile_id' => $profile->id]);
                }
            });
        }
    }

    public function down(): void
    {
        // Multiple profiles can now own the same title; merging them on
        // rollback would silently lose progress/favorites. Require an explicit
        // reviewed data migration instead of a destructive automatic rollback.
        throw new RuntimeException('Profile consumption requires a reviewed data migration before rollback.');
    }
};
