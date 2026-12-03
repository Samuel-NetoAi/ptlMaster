<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\CanalThemeVersion;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

/**
 * "Canais como objetos" — featured_in_launcher é o único gatilho que faz um
 * canal aparecer pro usuário final (GET /api/canais público filtra por
 * isso), substituindo as listas hardcoded que existiam no Flutter.
 */
class AdminCanalFeaturedTest extends TestCase
{
    use RefreshDatabase;

    private function publishTheme(Canal $canal): void
    {
        // canal_id não é mass-assignable (mesmo padrão de canal_id em
        // models escopados por tenant) — associar por fora antes do save().
        // uuid é preenchido sozinho pelo booted() do model.
        $theme = new CanalThemeVersion([
            'version' => 1,
            'status' => 'published',
            'source' => 'manual',
            'representative_color' => $canal->color,
            'primary' => $canal->color,
            'secondary' => '#FFFFFF',
            'background' => '#090B0A',
            'surface' => '#101713',
            'text_primary' => '#FFFFFF',
            'text_secondary' => '#A8B0AC',
            'border' => '#2A332F',
            'on_primary' => '#000000',
            'indicator' => $canal->color,
            'layout' => ['template' => 'tv-sim-brasil', 'schema_version' => 1, 'home_order' => ['hero', 'exclusives', 'topTen', 'continueWatching']],
            'published_at' => now(),
        ]);
        $theme->canal()->associate($canal);
        $theme->save();
    }

    public function test_super_admin_liga_destaque_de_canal_com_tema_publicado(): void
    {
        $super = User::factory()->admin()->create();
        $canal = Canal::factory()->notFeatured()->create(['slug' => 'canal-com-tema']);
        $this->publishTheme($canal);

        $this->actingAs($super)
            ->patchJson("/api/admin/canais/{$canal->uuid}/featured", ['featured_in_launcher' => true])
            ->assertOk()
            ->assertJsonPath('data.featured_in_launcher', true);

        $this->assertDatabaseHas('canais', ['id' => $canal->id, 'featured_in_launcher' => true]);
    }

    public function test_nao_deixa_destacar_canal_sem_tema_publicado(): void
    {
        $super = User::factory()->admin()->create();
        $canal = Canal::factory()->notFeatured()->create(['slug' => 'sem-tema']);

        $this->actingAs($super)
            ->patchJson("/api/admin/canais/{$canal->uuid}/featured", ['featured_in_launcher' => true])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'THEME_REQUIRED');

        $this->assertDatabaseHas('canais', ['id' => $canal->id, 'featured_in_launcher' => false]);
    }

    public function test_desligar_destaque_nao_exige_tema(): void
    {
        $super = User::factory()->admin()->create();
        $canal = Canal::factory()->create(['slug' => 'ja-destacado']);

        $this->actingAs($super)
            ->patchJson("/api/admin/canais/{$canal->uuid}/featured", ['featured_in_launcher' => false])
            ->assertOk()
            ->assertJsonPath('data.featured_in_launcher', false);
    }

    public function test_editor_nao_pode_alterar_destaque_mesmo_sendo_dono_do_canal(): void
    {
        $editor = User::factory()->editor()->create();
        $canal = Canal::factory()->notFeatured()->create(['slug' => 'canal-do-editor']);
        $this->publishTheme($canal);
        $editor->canais()->attach($canal->id);

        $this->actingAs($editor)
            ->patchJson("/api/admin/canais/{$canal->uuid}/featured", ['featured_in_launcher' => true])
            ->assertForbidden();
    }

    public function test_canal_inexistente_retorna_404(): void
    {
        $super = User::factory()->admin()->create();

        $this->actingAs($super)
            ->patchJson('/api/admin/canais/'.Str::uuid().'/featured', ['featured_in_launcher' => true])
            ->assertStatus(404);
    }

    public function test_lista_publica_so_mostra_canal_em_destaque(): void
    {
        Canal::factory()->create(['slug' => 'em-destaque']);
        Canal::factory()->notFeatured()->create(['slug' => 'fora-de-destaque']);

        $response = $this->getJson('/api/canais');

        $slugs = collect($response->json('data'))->pluck('slug');
        $this->assertContains('em-destaque', $slugs->all());
        $this->assertNotContains('fora-de-destaque', $slugs->all());
    }

    public function test_lista_publica_nao_vaza_featured_in_launcher(): void
    {
        Canal::factory()->create(['slug' => 'canal-y']);

        $response = $this->getJson('/api/canais');

        $item = collect($response->json('data'))->firstWhere('slug', 'canal-y');
        $this->assertArrayNotHasKey('featured_in_launcher', $item);
    }

    public function test_admin_index_reflete_featured_in_launcher(): void
    {
        $super = User::factory()->admin()->create();
        Canal::factory()->notFeatured()->create(['slug' => 'canal-z']);

        $response = $this->actingAs($super)->getJson('/api/admin/canais');

        $item = collect($response->json('data'))->firstWhere('slug', 'canal-z');
        $this->assertSame(false, $item['featured_in_launcher']);
    }
}
