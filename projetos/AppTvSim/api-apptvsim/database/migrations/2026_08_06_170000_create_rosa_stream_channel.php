<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    private const CANAL_UUID = '85ed231b-8b21-41df-b32e-70a500000001';

    private const THEME_UUID = '6b2a77c4-3f1e-4d90-9c84-70a500000002';

    public function up(): void
    {
        $canalId = DB::table('canais')->where('slug', 'rosa-stream')->value('id');
        if ($canalId === null) {
            $canalId = DB::table('canais')->insertGetId([
                'uuid' => self::CANAL_UUID,
                'slug' => 'rosa-stream',
                'name' => 'ROSA STREAM',
                'logo_url' => 'asset:assets/images/partners/rosa_stream/launcher_icon.webp',
                'header_logo_url' => 'asset:assets/images/partners/rosa_stream/header_logo.webp',
                'color' => '#FF2F7D',
                'tagline' => 'Assista. Sinta. Compartilhe.',
                'visibility' => 'public',
                'display_order' => 4,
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
            'representative_color' => '#FF2F7D',
            'primary' => '#FF2F7D',
            'secondary' => '#FFF1F7',
            'background' => '#120710',
            'surface' => '#24101D',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#DDB5C8',
            'border' => '#54213A',
            'on_primary' => '#2B071B',
            'indicator' => '#FF2F7D',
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
