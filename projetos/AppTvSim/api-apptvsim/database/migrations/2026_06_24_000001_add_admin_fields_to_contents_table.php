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
            $table->json('cast')->nullable()->after('genres');
            $table->string('director')->nullable()->after('cast');
            $table->boolean('is_published')->default(false)->after('director');
            $table->index('is_published');
            $table->softDeletes();
        });

        // Publica todo o catálogo existente para não quebrar o app Flutter após deploy.
        DB::table('contents')->update(['is_published' => true]);
    }

    public function down(): void
    {
        Schema::table('contents', function (Blueprint $table) {
            $table->dropIndex(['is_published']);
            $table->dropColumn(['cast', 'director', 'is_published', 'deleted_at']);
        });
    }
};
