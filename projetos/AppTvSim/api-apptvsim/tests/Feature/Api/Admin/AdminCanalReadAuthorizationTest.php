<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Achado moderado da auditoria de multi-tenancy (2026-08-06): o `index`
 * (listagem) desses controllers já era escopado aos canais do ator, mas os
 * endpoints de detalhe (show/preview) resolviam o recurso só pelo uuid, sem
 * checar canal — qualquer admin autenticado (inclusive viewer/editor sem
 * vínculo a nenhum canal) lia detalhe de recurso de canal alheio sabendo o
 * uuid. Ver AuthorizesCanalWrites::assertCanReadCanal.
 */
class AdminCanalReadAuthorizationTest extends TestCase
{
    use RefreshDatabase;

    private Canal $outroCanal;

    protected function setUp(): void
    {
        parent::setUp();
        $this->outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
    }

    private function editorSemAcesso(): User
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->outroCanal->id);

        return $editor;
    }

    private function editorComAcesso(): User
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        return $editor;
    }

    // ── AdminContentController::show ────────────────────────────────────────

    public function test_content_show_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $content = Content::factory()->movie()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/contents/{$content->uuid}")
            ->assertStatus(404);
    }

    public function test_content_show_retorna_200_para_editor_do_proprio_canal(): void
    {
        $content = Content::factory()->movie()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorComAcesso())
            ->getJson("/api/admin/contents/{$content->uuid}")
            ->assertStatus(200);
    }

    // ── AdminSeasonController::index/show ───────────────────────────────────

    public function test_season_index_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $series = Content::factory()->series()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/contents/{$series->uuid}/seasons")
            ->assertStatus(404);
    }

    public function test_season_show_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $series = Content::factory()->series()->create(['canal_id' => $this->defaultCanal->id]);
        $season = Season::factory()->for($series)->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}")
            ->assertStatus(404);
    }

    // ── AdminEpisodeController::index/show ──────────────────────────────────

    public function test_episode_index_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $series = Content::factory()->series()->create(['canal_id' => $this->defaultCanal->id]);
        $season = Season::factory()->for($series)->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes")
            ->assertStatus(404);
    }

    public function test_episode_show_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $series = Content::factory()->series()->create(['canal_id' => $this->defaultCanal->id]);
        $season = Season::factory()->for($series)->create(['canal_id' => $this->defaultCanal->id]);
        $episode = Episode::factory()->for($season)->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}")
            ->assertStatus(404);
    }

    // ── AdminShortsController::show/preview ─────────────────────────────────

    public function test_short_show_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_short_preview_de_outro_canal_retorna_404_para_editor_sem_acesso(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id, 'video_ref' => null]);

        $this->actingAs($this->editorSemAcesso())
            ->getJson("/api/admin/shorts/{$short->uuid}/preview")
            ->assertStatus(404);
    }
}
