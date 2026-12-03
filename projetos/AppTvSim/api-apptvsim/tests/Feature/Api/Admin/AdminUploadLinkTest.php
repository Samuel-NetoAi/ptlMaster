<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * `PATCH /admin/upload/link` não tinha nenhuma cobertura de teste. Achado
 * crítico da auditoria de multi-tenancy (2026-08-06): o endpoint vinculava
 * `video_ref` a qualquer content/episode por uuid sem checar `admin_canal` —
 * um editor vinculado só a outro canal conseguia religar vídeo em conteúdo
 * alheio.
 */
class AdminUploadLinkTest extends TestCase
{
    use RefreshDatabase;

    public function test_editor_de_outro_canal_nao_pode_vincular_video_a_conteudo_alheio(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($outroCanal->id);

        $content = Content::factory()->movie()->create([
            'canal_id' => $this->defaultCanal->id,
            'video_ref' => null,
        ]);

        $this->actingAs($editor)
            ->patchJson('/api/admin/upload/link', [
                'video_ref' => 'video-novo',
                'target_type' => 'content',
                'target_id' => $content->uuid,
            ])
            ->assertStatus(403)
            ->assertJsonPath('error.code', 'FORBIDDEN');

        $this->assertDatabaseHas('contents', ['id' => $content->id, 'video_ref' => null]);
    }

    public function test_editor_do_proprio_canal_pode_vincular_video(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $content = Content::factory()->movie()->create([
            'canal_id' => $this->defaultCanal->id,
            'video_ref' => null,
        ]);

        $this->actingAs($editor)
            ->patchJson('/api/admin/upload/link', [
                'video_ref' => 'video-novo',
                'target_type' => 'content',
                'target_id' => $content->uuid,
            ])
            ->assertStatus(200);

        $this->assertDatabaseHas('contents', ['id' => $content->id, 'video_ref' => 'video-novo']);
    }

    public function test_super_admin_pode_vincular_video_em_qualquer_canal(): void
    {
        $super = User::factory()->admin()->create();
        $content = Content::factory()->movie()->create([
            'canal_id' => $this->defaultCanal->id,
            'video_ref' => null,
        ]);

        $this->actingAs($super)
            ->patchJson('/api/admin/upload/link', [
                'video_ref' => 'video-novo',
                'target_type' => 'content',
                'target_id' => $content->uuid,
            ])
            ->assertStatus(200);

        $this->assertDatabaseHas('contents', ['id' => $content->id, 'video_ref' => 'video-novo']);
    }
}
