<?php

namespace Database\Seeders;

use App\Models\Canal;
use Illuminate\Database\Seeder;

/**
 * Canais do lançamento — ver .specs/canais-multi-tenant-painel-inicial.md.
 *
 * `tv-sim-brasil` é também o canal usado no backfill de `canal_id` do
 * conteúdo já existente em produção (item 2 do roadmap) — não é um canal
 * "default" à parte, é o próprio app atual virando um canal como os outros.
 *
 * `logo_url` aponta pra assets já empacotados no Flutter (prefixo `asset:`,
 * convenção já usada em `thumbnail_url`/`banner_url` de Content — ver
 * `CatalogArtwork` no app). São placeholders de dev/teste; os canais reais
 * de lançamento (além destes quatro) e suas logos definitivas ficam TBD.
 *
 * `admin_canal` (item 3 — quem é editor de qual canal) não é semeado aqui de
 * propósito: todos os admins hoje (AdminUsersSeeder) são super_admin, que já
 * ignora admin_canal (bypass, ver Canal::isWritableBy()) — não há editor real
 * ainda pra vincular, e fabricar um vínculo fake seria pior que deixar em
 * aberto. Atribuir `$user->canais()->attach($canal->id)` quando o primeiro
 * editor de verdade existir.
 */
class CanalSeeder extends Seeder
{
    public function run(): void
    {
        $canais = [
            [
                'slug' => 'tv-sim-brasil',
                'name' => 'TV Sim Brasil',
                'logo_url' => 'asset:assets/images/app_icon.png',
                'header_logo_url' => null,
                'color' => '#17C984',
                'tagline' => null,
                'visibility' => 'public',
                'display_order' => 1,
                'is_active' => true,
            ],
            [
                'slug' => 'grupo-rhsim',
                'name' => 'GrupoRHSim',
                'logo_url' => 'asset:assets/images/partners/grupo_rhsim/launcher_icon.png',
                'header_logo_url' => 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
                'color' => '#18C98B',
                'tagline' => 'Pessoas criam conexões',
                'visibility' => 'public',
                'display_order' => 2,
                'is_active' => true,
            ],
            [
                'slug' => 'str6aming',
                'name' => 'STR6AMING',
                'logo_url' => 'asset:assets/images/partners/str6aming/launcher_icon.png',
                'header_logo_url' => 'asset:assets/images/partners/str6aming/launcher_icon.png',
                'color' => '#C03AF3',
                'tagline' => 'Jogue. Assista. Conecte.',
                'visibility' => 'public',
                'display_order' => 3,
                'is_active' => true,
            ],
            [
                'slug' => 'rosa-stream',
                'name' => 'ROSA STREAM',
                'logo_url' => 'asset:assets/images/partners/rosa_stream/launcher_icon.webp',
                'header_logo_url' => 'asset:assets/images/partners/rosa_stream/header_logo.webp',
                'color' => '#FF2F7D',
                'tagline' => 'Assista. Sinta. Compartilhe.',
                'visibility' => 'public',
                'display_order' => 4,
                'is_active' => true,
            ],
        ];

        foreach ($canais as $data) {
            Canal::firstOrCreate(['slug' => $data['slug']], $data);
        }
    }
}
