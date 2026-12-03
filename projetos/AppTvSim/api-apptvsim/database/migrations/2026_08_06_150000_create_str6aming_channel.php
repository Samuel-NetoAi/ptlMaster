<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    private const CANAL_UUID = '2f2bd92f-8e62-46e5-92ff-c9d7bfbc15a3';

    private const THEME_UUID = 'cf811fc6-cc28-4e28-b6a1-ecdc8ee7ec31';

    public function up(): void
    {
        // Também normaliza instalações que já executaram a migration anterior
        // do GrupoRHSim antes da adoção da regra de três.
        DB::table('canais')->where('slug', 'grupo-rhsim')->update([
            'tagline' => 'Pessoas criam conexões',
            'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
            'updated_at' => now(),
        ]);

        $canalId = DB::table('canais')->where('slug', 'str6aming')->value('id');
        if ($canalId === null) {
            $canalId = DB::table('canais')->insertGetId([
                'uuid' => self::CANAL_UUID,
                'slug' => 'str6aming',
                'name' => 'STR6AMING',
                'logo_url' => 'asset:assets/images/partners/str6aming/launcher_icon.png',
                'header_logo_url' => 'asset:assets/images/partners/str6aming/launcher_icon.png',
                'color' => '#C03AF3',
                'tagline' => 'Jogue. Assista. Conecte.',
                'visibility' => 'public',
                'display_order' => 3,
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
            'representative_color' => '#C03AF3',
            'primary' => '#39C6FF',
            'secondary' => '#FFFFFF',
            'background' => '#18072D',
            'surface' => '#26113D',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#CDB7DE',
            'border' => '#51306A',
            'on_primary' => '#071640',
            'indicator' => '#39C6FF',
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
        DB::table('canais')->where('slug', 'grupo-rhsim')->update([
            'tagline' => 'Pessoas conectadas, histórias em movimento',
            'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/launcher_icon.png',
            'updated_at' => now(),
        ]);
    }
};
