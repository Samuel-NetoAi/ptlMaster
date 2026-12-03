<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Fase 2/3 do rollout de canal_id em communities/community_posts/linha_posts
 * — ver 2026_08_07_100000_add_canal_id_to_communities_and_linha_root_tables.
 * Mesmo raciocínio de 2026_07_27_130001 (backfill das tabelas core): todo
 * dado existente hoje (inclusive o que CommunitySeeder/LinhaPostSeeder já
 * tiverem criado em algum ambiente) já É TV Sim Brasil — não é um canal
 * "default" à parte.
 *
 * Find-or-create do canal aqui (em vez de depender só do CanalSeeder já ter
 * rodado) deixa esta migration segura em qualquer ordem de execução, mesmo
 * padrão de 2026_07_27_130001.
 */
return new class extends Migration
{
    private const TABLES = [
        'communities',
        'community_posts',
        'linha_posts',
    ];

    public function up(): void
    {
        $canalId = DB::table('canais')->where('slug', 'tv-sim-brasil')->value('id');

        if ($canalId === null) {
            $canalId = DB::table('canais')->insertGetId([
                'uuid' => (string) Str::uuid(),
                'slug' => 'tv-sim-brasil',
                'name' => 'TV Sim Brasil',
                'logo_url' => 'asset:assets/images/app_icon.png',
                'header_logo_url' => null,
                'color' => '#17C984',
                'tagline' => null,
                'visibility' => 'public',
                'display_order' => 1,
                'is_active' => true,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        foreach (self::TABLES as $table) {
            DB::table($table)->whereNull('canal_id')->update(['canal_id' => $canalId]);
        }
    }

    public function down(): void
    {
        // Reversão intencionalmente no-op — canal_id ainda é nullable neste
        // ponto do rollout, e não há estado anterior significativo a
        // restaurar (mesmo padrão de 2026_07_27_130001).
    }
};
