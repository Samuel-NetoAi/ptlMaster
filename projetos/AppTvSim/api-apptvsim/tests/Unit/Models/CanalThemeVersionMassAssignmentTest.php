<?php

namespace Tests\Unit\Models;

use App\Models\Canal;
use App\Models\CanalThemeVersion;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Achado moderado da auditoria de multi-tenancy (2026-08-06):
 * CanalThemeVersion.canal_id nunca deveria ser mass-assignable (mesmo
 * princípio dos models BelongsToCanal — mover um registro pra outro canal
 * via payload é sempre um bug de segurança em potencial). Hoje é sempre
 * atribuído via `$draft->canal()->associate($lockedCanal)`
 * (AdminCanalThemeController), nunca por fill()/create() com array — este
 * teste garante que uma regressão futura (ex.: alguém trocar por
 * `CanalThemeVersion::create($request->all())`) quebra a suíte em vez de
 * virar um vazamento silencioso cross-canal.
 */
class CanalThemeVersionMassAssignmentTest extends TestCase
{
    use RefreshDatabase;

    public function test_canal_id_nao_e_mass_assignable(): void
    {
        $canal = Canal::factory()->create(['slug' => 'canal-a']);
        $outro = Canal::factory()->create(['slug' => 'canal-b']);

        $theme = new CanalThemeVersion([
            'version' => 1,
            'status' => 'draft',
            'primary' => '#17C984',
            'secondary' => '#0E7A52',
            'background' => '#0B0F0D',
            'surface' => '#141A17',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#B3B8B6',
            'border' => '#22302A',
            'on_primary' => '#000000',
            'indicator' => '#17C984',
            'layout' => ['template' => 'tv-sim-brasil', 'schema_version' => 1, 'home_order' => ['hero']],
        ]);
        $theme->canal()->associate($canal);
        $theme->save();

        $theme->fill(['canal_id' => $outro->id]);

        $this->assertSame($canal->id, $theme->canal_id);
    }
}
