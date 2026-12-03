<?php

namespace Tests\Feature\Api\Admin;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminCanalThemeTest extends TestCase
{
    use RefreshDatabase;

    public function test_editor_vinculado_recebe_tema_inicial_publicado_sem_criar_versao(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $response = $this->actingAs($editor)->getJson($this->themeUrl());

        $response->assertOk()
            ->assertJsonPath('data.template.layout.template', 'tv-sim-brasil')
            ->assertJsonPath('data.template.layout.home_order.0', 'hero')
            ->assertJsonPath('data.draft', null)
            ->assertJsonPath('data.published.version', 1)
            ->assertJsonPath('data.published.status', 'published');
        $this->assertSame(1, $this->defaultCanal->themeVersions()->count());
    }

    public function test_editor_sem_vinculo_nao_acessa_tema_do_canal(): void
    {
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)->getJson($this->themeUrl())
            ->assertForbidden()
            ->assertJsonPath('error.code', 'FORBIDDEN');
    }

    public function test_viewer_pode_ver_mas_nao_pode_alterar_tema(): void
    {
        $viewer = User::factory()->viewer()->create();
        $viewer->canais()->attach($this->defaultCanal->id);

        $this->actingAs($viewer)->getJson($this->themeUrl())->assertOk();
        $this->actingAs($viewer)->postJson("{$this->themeUrl()}/draft/template")
            ->assertForbidden();
    }

    public function test_cria_ajusta_e_publica_versao_com_contrato_publico(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $created = $this->actingAs($editor)
            ->postJson("{$this->themeUrl()}/draft/template")
            ->assertOk()
            ->assertJsonPath('data.version', 2)
            ->assertJsonPath('data.status', 'draft')
            ->assertJsonPath('data.source', 'template');

        $theme = $created->json('data');
        $theme['source'] = 'manual';
        $theme['tokens']['primary'] = '#17C984';
        $theme['tokens']['indicator'] = '#17C984';
        $theme['tokens']['on_primary'] = '#000000';

        $response = $this->actingAs($editor)
            ->putJson("{$this->themeUrl()}/draft", [
                'version' => $theme['version'],
                'source' => $theme['source'],
                'representative_color' => $theme['representative_color'],
                'tokens' => $theme['tokens'],
                'layout' => $theme['layout'],
            ])
            ->assertOk()
            ->assertJsonPath('data.source', 'manual');

        $this->actingAs($editor)
            ->postJson("{$this->themeUrl()}/publish", ['version' => $theme['version']])
            ->assertOk()
            ->assertJsonPath('data.status', 'published')
            ->assertJsonPath('data.tokens.primary', '#17C984');

        $this->getJson("/api/canais/{$this->defaultCanal->slug}")
            ->assertOk()
            ->assertJsonPath('data.theme.version', 2)
            ->assertJsonPath('data.theme.status', 'published')
            ->assertJsonPath('data.theme.tokens.primary', '#17C984');

        $this->assertDatabaseHas('canais', [
            'id' => $this->defaultCanal->id,
            'color' => '#17C984',
        ]);
    }

    public function test_rejeita_ajuste_manual_com_contraste_inseguro(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);
        $theme = $this->actingAs($editor)
            ->postJson("{$this->themeUrl()}/draft/template")
            ->json('data');

        $theme['tokens']['text_primary'] = $theme['tokens']['background'];

        $response = $this->actingAs($editor)
            ->putJson("{$this->themeUrl()}/draft", [
                'version' => $theme['version'],
                'source' => 'manual',
                'representative_color' => $theme['representative_color'],
                'tokens' => $theme['tokens'],
                'layout' => $theme['layout'],
            ])
            ->assertUnprocessable();

        $this->assertArrayHasKey('tokens.text_primary', $response->json('error.details'));
    }

    public function test_nova_publicacao_arquiva_anterior_e_protege_contra_versao_obsoleta(): void
    {
        $super = User::factory()->admin()->create();

        $second = $this->actingAs($super)
            ->postJson("{$this->themeUrl()}/draft/template")
            ->assertJsonPath('data.version', 2);
        $this->actingAs($super)
            ->postJson("{$this->themeUrl()}/publish", ['version' => 2])
            ->assertOk();
        $third = $this->actingAs($super)
            ->postJson("{$this->themeUrl()}/draft/template")
            ->assertJsonPath('data.version', 3);

        $this->actingAs($super)
            ->postJson("{$this->themeUrl()}/publish", ['version' => $second->json('data.version')])
            ->assertStatus(409)
            ->assertJsonPath('error.code', 'THEME_VERSION_CONFLICT')
            ->assertJsonPath('error.details.current_version', 3);

        $this->actingAs($super)
            ->postJson("{$this->themeUrl()}/publish", ['version' => $third->json('data.version')])
            ->assertOk();

        $this->assertSame(2, $this->defaultCanal->themeVersions()->where('status', 'archived')->count());
        $this->assertSame(1, $this->defaultCanal->themeVersions()->where('status', 'published')->count());
    }

    private function themeUrl(): string
    {
        return "/api/admin/canais/{$this->defaultCanal->uuid}/theme";
    }
}
