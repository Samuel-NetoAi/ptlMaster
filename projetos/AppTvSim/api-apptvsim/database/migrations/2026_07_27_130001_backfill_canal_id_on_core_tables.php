<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Fase 2/3 do rollout de canal_id — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Backend — migrations e
 * dados. Todo conteúdo existente hoje já É o app TV Sim Brasil (decisão do
 * item 0: TV SIM Brasil vira um canal como os outros) — não é um canal
 * "default" à parte, é o próprio canal real.
 *
 * Find-or-create do canal aqui (em vez de depender só do CanalSeeder já ter
 * rodado) deixa esta migration segura em qualquer ordem de execução — um
 * `php artisan migrate` do zero, sem seed antes, ainda funciona. Os dados
 * espelham exatamente o CanalSeeder; se divergirem no futuro, o Seeder é
 * quem deve ser considerado a fonte de verdade (esta migration só roda uma
 * vez por ambiente).
 */
return new class extends Migration
{
    private const TABLES = [
        'contents',
        'categories',
        'seasons',
        'episodes',
        'watch_progress',
        'watchlist_items',
        'content_views',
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
        // Reversão intencionalmente no-op: voltar canal_id pra null é seguro
        // (a coluna ainda é nullable neste ponto do rollout) mas não há
        // estado anterior significativo pra restaurar — o backfill não perde
        // informação que valha desfazer.
    }
};
