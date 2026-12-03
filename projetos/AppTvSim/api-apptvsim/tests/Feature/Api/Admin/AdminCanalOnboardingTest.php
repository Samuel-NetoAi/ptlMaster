<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AdminCanalOnboardingTest extends TestCase
{
    use RefreshDatabase;

    public function test_fluxo_completo_cadastra_logo_gera_paleta_e_publica_terceiro_canal(): void
    {
        Storage::fake('public');
        $super = User::factory()->admin()->create();

        $created = $this->actingAs($super)->postJson('/api/admin/canais', [
            'name' => 'Canal Violeta',
            'slug' => 'canal-violeta',
            'color' => '#8B5CF6',
            'tagline' => 'Um canal criado sem código novo',
            'display_order' => 30,
        ])->assertCreated()
            ->assertJsonPath('data.slug', 'canal-violeta')
            ->assertJsonPath('data.theme_version', null);

        $uuid = $created->json('data.id');
        $upload = $this->actingAs($super)->postJson(
            "/api/admin/canais/{$uuid}/logo",
            ['image' => $this->solidPng('#C026D3')],
        )->assertOk()
            ->assertJsonPath('data.draft.version', 1)
            ->assertJsonPath('data.draft.status', 'draft')
            ->assertJsonPath('data.draft.source', 'generated')
            ->assertJsonPath('data.draft.representative_color', '#C026D3')
            ->assertJsonPath('data.draft.layout.template', 'tv-sim-brasil');

        $this->assertNotEmpty(Storage::disk('public')->allFiles("images/canais/{$uuid}"));
        $this->assertStringContainsString('/storage/images/canais/', $upload->json('data.canal.logo_url'));

        $this->actingAs($super)
            ->postJson("/api/admin/canais/{$uuid}/theme/publish", ['version' => 1])
            ->assertOk()
            ->assertJsonPath('data.status', 'published');

        $this->getJson('/api/canais/canal-violeta')
            ->assertOk()
            ->assertJsonPath('data.theme.version', 1)
            ->assertJsonPath('data.theme.source', 'generated')
            ->assertJsonPath('data.theme.representative_color', '#C026D3')
            ->assertJsonPath('data.theme.layout.home_order.0', 'hero');
    }

    public function test_apenas_super_admin_cria_canal(): void
    {
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)->postJson('/api/admin/canais', [
            'name' => 'Sem permissão',
            'slug' => 'sem-permissao',
            'color' => '#17C984',
        ])->assertForbidden();
    }

    public function test_editor_vinculado_pode_enviar_logo_e_outro_editor_nao(): void
    {
        Storage::fake('public');
        $canal = Canal::factory()->create(['slug' => 'canal-editor']);
        $editor = User::factory()->editor()->create();
        $outsider = User::factory()->editor()->create();
        $editor->canais()->attach($canal->id);

        $this->actingAs($outsider)->postJson(
            "/api/admin/canais/{$canal->uuid}/logo",
            ['image' => $this->solidPng('#17C984')],
        )->assertForbidden();

        $this->actingAs($editor)->postJson(
            "/api/admin/canais/{$canal->uuid}/logo",
            ['image' => $this->solidPng('#17C984')],
        )->assertOk()->assertJsonPath('data.draft.source', 'generated');
    }

    public function test_grupo_rhsim_existe_com_tema_persistido(): void
    {
        $this->getJson('/api/canais/grupo-rhsim')
            ->assertOk()
            ->assertJsonPath('data.name', 'GrupoRHSim')
            ->assertJsonPath('data.tagline', 'Pessoas criam conexões')
            ->assertJsonPath('data.theme.version', 1)
            ->assertJsonPath('data.theme.layout.template', 'tv-sim-brasil')
            ->assertJsonPath('data.theme.tokens.primary', '#18C98B');
    }

    public function test_str6aming_existe_com_tema_persistido_e_regra_de_tres(): void
    {
        $this->getJson('/api/canais/str6aming')
            ->assertOk()
            ->assertJsonPath('data.name', 'STR6AMING')
            ->assertJsonPath('data.tagline', 'Jogue. Assista. Conecte.')
            ->assertJsonPath('data.theme.version', 1)
            ->assertJsonPath('data.theme.layout.template', 'tv-sim-brasil')
            ->assertJsonPath('data.theme.tokens.primary', '#39C6FF')
            ->assertJsonPath('data.theme.tokens.background', '#18072D');
    }

    public function test_rosa_stream_existe_com_tema_persistido_e_layout_canonico(): void
    {
        $this->getJson('/api/canais/rosa-stream')
            ->assertOk()
            ->assertJsonPath('data.name', 'ROSA STREAM')
            ->assertJsonPath('data.tagline', 'Assista. Sinta. Compartilhe.')
            ->assertJsonPath('data.theme.version', 1)
            ->assertJsonPath('data.theme.layout.template', 'tv-sim-brasil')
            ->assertJsonPath('data.theme.tokens.primary', '#FF2F7D')
            ->assertJsonPath('data.theme.tokens.background', '#120710');
    }

    public function test_logo_neutra_usa_cor_de_fallback_do_canal(): void
    {
        Storage::fake('public');
        $super = User::factory()->admin()->create();
        $canal = Canal::factory()->create([
            'slug' => 'fallback-da-logo',
            'color' => '#8B5CF6',
        ]);

        $this->actingAs($super)->postJson(
            "/api/admin/canais/{$canal->uuid}/logo",
            ['image' => $this->solidPng('#000000')],
        )->assertOk()
            ->assertJsonPath('data.draft.source', 'generated')
            ->assertJsonPath('data.draft.representative_color', '#8B5CF6');
    }

    public function test_logo_com_dimensao_excessiva_e_recusada_antes_de_decodificar(): void
    {
        Storage::fake('public');
        $super = User::factory()->admin()->create();
        $canal = Canal::factory()->create(['slug' => 'canal-logo-gigante']);

        // Largura 2500 (> teto de 2000) já basta pra Rule::dimensions()
        // recusar — altura 1 mantém o bitmap do teste em poucos KB, sem
        // repetir aqui a mesma pressão de memória que a validação existe
        // pra barrar antes do imagecreatefromstring em
        // ChannelLogoPaletteExtractor.
        $this->actingAs($super)->postJson(
            "/api/admin/canais/{$canal->uuid}/logo",
            ['image' => $this->solidPng('#17C984', 2500, 1)],
        )->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR')
            ->assertJsonStructure(['error' => ['details' => ['image']]]);

        $this->assertEmpty(Storage::disk('public')->allFiles("images/canais/{$canal->uuid}"));
    }

    private function solidPng(string $hex, int $width = 24, int $height = 24): UploadedFile
    {
        $image = imagecreatetruecolor($width, $height);
        $color = imagecolorallocate(
            $image,
            hexdec(substr($hex, 1, 2)),
            hexdec(substr($hex, 3, 2)),
            hexdec(substr($hex, 5, 2)),
        );
        imagefill($image, 0, 0, $color);
        ob_start();
        imagepng($image);
        $bytes = ob_get_clean();
        imagedestroy($image);

        return UploadedFile::fake()->createWithContent('logo.png', $bytes);
    }
}
