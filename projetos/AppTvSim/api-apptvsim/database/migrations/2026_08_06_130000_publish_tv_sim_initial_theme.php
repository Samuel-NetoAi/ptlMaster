<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    private const THEME_UUID = '8f6c6b4d-6670-4e43-95f2-60fbd691d421';

    public function up(): void
    {
        $canalId = DB::table('canais')->where('slug', 'tv-sim-brasil')->value('id');
        if ($canalId === null) {
            return;
        }

        $alreadyPublished = DB::table('canal_theme_versions')
            ->where('canal_id', $canalId)
            ->where('status', 'published')
            ->exists();
        if ($alreadyPublished) {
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
            'representative_color' => '#17C984',
            // Preserva exatamente a identidade canônica já usada pelo app.
            'primary' => '#17C984',
            'secondary' => '#3FD89B',
            'background' => '#1B1D20',
            'surface' => '#24272B',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#9BA7A1',
            'border' => '#303734',
            'on_primary' => '#0B0F0D',
            'indicator' => '#17C984',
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
    }
};
