<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    private const CANAL_UUID = '9ec3216e-5ca0-4b35-9307-72a771b36c71';

    private const THEME_UUID = '3d830275-cc68-4770-bc18-1d2fb1d314e9';

    public function up(): void
    {
        $canalId = DB::table('canais')->where('slug', 'grupo-rhsim')->value('id');
        if ($canalId === null) {
            $canalId = DB::table('canais')->insertGetId([
                'uuid' => self::CANAL_UUID,
                'slug' => 'grupo-rhsim',
                'name' => 'GrupoRHSim',
                'logo_url' => 'asset:assets/images/partners/grupo_rhsim/launcher_icon.png',
                'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
                'color' => '#18C98B',
                'tagline' => 'Pessoas criam conexões',
                'visibility' => 'public',
                'display_order' => 2,
                'is_active' => true,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        $hasPublishedTheme = DB::table('canal_theme_versions')
            ->where('canal_id', $canalId)
            ->where('status', 'published')
            ->exists();
        if ($hasPublishedTheme) {
            return;
        }

        $version = ((int) DB::table('canal_theme_versions')
            ->where('canal_id', $canalId)
            ->max('version')) + 1;
        DB::table('canal_theme_versions')->insert([
            'uuid' => self::THEME_UUID,
            'canal_id' => $canalId,
            'version' => $version,
            'status' => 'published',
            'source' => 'manual',
            'representative_color' => '#18C98B',
            'primary' => '#18C98B',
            'secondary' => '#FFFFFF',
            'background' => '#050706',
            'surface' => '#101713',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#AAB8B1',
            'border' => '#26352E',
            'on_primary' => '#000000',
            'indicator' => '#18C98B',
            'layout' => json_encode([
                'template' => 'tv-sim-brasil',
                'schema_version' => 1,
                'home_order' => ['hero', 'exclusives', 'topTen', 'continueWatching'],
            ], JSON_THROW_ON_ERROR),
            'created_by' => null,
            'published_by' => null,
            'published_at' => now(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    public function down(): void
    {
        DB::table('canal_theme_versions')->where('uuid', self::THEME_UUID)->delete();
        DB::table('canais')->where('uuid', self::CANAL_UUID)->delete();
    }
};
