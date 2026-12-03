<?php

namespace Tests\Feature\Api\Progress;

use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use App\Models\WatchProgress;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ProgressTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_salvamento_de_progresso_tem_teto_generoso(): void
    {
        // O player salva a cada 10s (~6/min por sessao), entao o teto aqui e
        // piso contra automacao e nao controle fino: apertar arriscaria
        // quebrar playback sem ganho — a rota so mexe no proprio dado.
        $content = Content::factory()->movie()->create(['duration_minutes' => 100]);

        for ($i = 0; $i < 120; $i++) {
            $this->actingAs($this->user)
                ->putJson("/api/progress/{$content->uuid}", [
                    'position_seconds' => $i,
                    'completed' => false,
                ])
                ->assertStatus(200);
        }

        $this->actingAs($this->user)
            ->putJson("/api/progress/{$content->uuid}", [
                'position_seconds' => 999,
                'completed' => false,
            ])
            ->assertStatus(429)
            ->assertJsonPath('error.code', 'TOO_MANY_REQUESTS');
    }

    public function test_show_retorna_progresso_vazio_quando_ainda_nao_existe(): void
    {
        $content = Content::factory()->movie()->create(['duration_minutes' => 100]);

        $this->actingAs($this->user)
            ->getJson("/api/progress/{$content->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.progress.position_seconds', 0)
            ->assertJsonPath('data.progress.completed', false)
            ->assertJsonPath('data.progress.duration_seconds', 6000);
    }

    public function test_update_salva_e_show_retoma_progresso(): void
    {
        $content = Content::factory()->movie()->create(['duration_minutes' => 100]);

        $this->actingAs($this->user)
            ->putJson("/api/progress/{$content->uuid}", [
                'position_seconds' => 245,
                'completed' => false,
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.progress.position_seconds', 245);

        $this->actingAs($this->user)
            ->getJson("/api/progress/{$content->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.progress.position_seconds', 245);
    }

    public function test_update_com_episodio_valido_associa_progresso(): void
    {
        $content = Content::factory()->series()->create();
        $season = Season::factory()->for($content)->create(['number' => 2]);
        $episode = Episode::factory()->for($season)->create([
            'number' => 3,
            'duration_minutes' => 44,
        ]);

        $this->actingAs($this->user)
            ->putJson("/api/progress/{$content->uuid}", [
                'episode_id' => $episode->uuid,
                'position_seconds' => 900,
                'completed' => false,
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.progress.episode_id', $episode->uuid)
            ->assertJsonPath('data.progress.episode_number', 3)
            ->assertJsonPath('data.progress.season_number', 2)
            ->assertJsonPath('data.progress.duration_seconds', 2640);
    }

    public function test_update_rejeita_episodio_de_outro_conteudo(): void
    {
        $content = Content::factory()->series()->create();
        $otherContent = Content::factory()->series()->create();
        $otherSeason = Season::factory()->for($otherContent)->create();
        $episode = Episode::factory()->for($otherSeason)->create();

        $this->actingAs($this->user)
            ->putJson("/api/progress/{$content->uuid}", [
                'episode_id' => $episode->uuid,
                'position_seconds' => 10,
                'completed' => false,
            ])
            ->assertStatus(422);
    }

    public function test_index_lista_apenas_itens_com_progresso(): void
    {
        $content = Content::factory()->movie()->create();
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $content->id,
            'position_seconds' => 120,
            'completed' => false,
            'last_watched_at' => now(),
        ]);

        $this->actingAs($this->user)
            ->getJson('/api/progress')
            ->assertStatus(200)
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.content.id', $content->uuid);
    }

    public function test_index_nao_quebra_com_conteudo_despublicado_no_historico(): void
    {
        $visivel = Content::factory()->movie()->create(['title' => 'Ainda no ar']);
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $visivel->id,
            'position_seconds' => 60,
            'completed' => false,
            'last_watched_at' => now(),
        ]);

        $removido = Content::factory()->movie()->create(['title' => 'Removido depois']);
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $removido->id,
            'position_seconds' => 120,
            'completed' => false,
            'last_watched_at' => now()->subMinute(),
        ]);
        $removido->update(['is_published' => false]);

        $this->actingAs($this->user)
            ->getJson('/api/progress')
            ->assertStatus(200)
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.content.id', $visivel->uuid)
            ->assertJsonPath('meta.total', 1);
    }

    public function test_index_nao_inclui_short(): void
    {
        $filme = Content::factory()->movie()->create(['title' => 'Filme normal']);
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $filme->id,
            'position_seconds' => 60,
            'completed' => false,
            'last_watched_at' => now(),
        ]);

        $short = Content::factory()->create(['type' => 'short', 'title' => 'Short vazado']);
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $short->id,
            'position_seconds' => 10,
            'completed' => false,
            'last_watched_at' => now(),
        ]);

        $this->actingAs($this->user)
            ->getJson('/api/progress')
            ->assertStatus(200)
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.content.id', $filme->uuid);
    }

    public function test_duracao_real_e_posicao_recuada_sao_preservadas(): void
    {
        $content = Content::factory()->movie()->create(['duration_minutes' => 100]);
        foreach ([500, 125] as $position) {
            $this->actingAs($this->user)->putJson("/api/progress/{$content->uuid}", [
                'position_seconds' => $position,
                'duration_seconds' => 1000,
                'completed' => false,
            ])->assertOk();
        }
        $this->actingAs($this->user)->getJson("/api/progress/{$content->uuid}")
            ->assertOk()
            ->assertJsonPath('data.progress.position_seconds', 125)
            ->assertJsonPath('data.progress.duration_seconds', 1000)
            ->assertJsonPath('data.progress.percent_complete', 13);
    }

    public function test_concluidos_nao_ocupam_o_limite_de_continuar_assistindo(): void
    {
        foreach ([false, true] as $completed) {
            $content = Content::factory()->movie()->create();
            WatchProgress::create([
                'user_id' => $this->user->id,
                'content_id' => $content->id,
                'position_seconds' => 60,
                'completed' => $completed,
                'last_watched_at' => $completed ? now() : now()->subMinute(),
            ]);
        }
        $this->actingAs($this->user)->getJson('/api/progress?per_page=1')
            ->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.progress.completed', false);
    }

    public function test_destroy_reseta_progresso(): void
    {
        $content = Content::factory()->movie()->create();
        WatchProgress::create([
            'user_id' => $this->user->id,
            'content_id' => $content->id,
            'position_seconds' => 120,
            'completed' => false,
            'last_watched_at' => now(),
        ]);

        $this->actingAs($this->user)
            ->deleteJson("/api/progress/{$content->uuid}")
            ->assertStatus(200);

        $this->assertDatabaseHas('watch_progress', [
            'user_id' => $this->user->id,
            'content_id' => $content->id,
            'position_seconds' => 0,
        ]);
        $this->actingAs($this->user)->getJson("/api/progress/{$content->uuid}")
            ->assertOk()->assertJsonPath('data.progress.cleared', true);
    }
}
