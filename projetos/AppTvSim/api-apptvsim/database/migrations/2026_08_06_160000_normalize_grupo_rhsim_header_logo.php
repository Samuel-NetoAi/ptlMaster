<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::table('canais')->where('slug', 'grupo-rhsim')->update([
            'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
            'updated_at' => now(),
        ]);
    }

    public function down(): void
    {
        DB::table('canais')->where('slug', 'grupo-rhsim')->update([
            'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/launcher_icon.png',
            'updated_at' => now(),
        ]);
    }
};
