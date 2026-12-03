<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminSeasonEpisodeTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
    }

    public function test_admin_cria_temporada_em_serie(): void
    {
        $series = Content::factory()->series()->create();

        $response = $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons", [
                'number' => 1,
                'title' => 'Temporada 1',
                'release_year' => 2025,
            ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.number', 1)
            ->assertJsonPath('data.title', 'Temporada 1');

        $this->assertDatabaseHas('seasons', ['content_id' => $series->id, 'number' => 1]);
    }

    public function test_nao_permite_temporada_em_filme(): void
    {
        $movie = Content::factory()->movie()->create();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$movie->uuid}/seasons", [
                'number' => 1,
                'title' => 'Temporada 1',
                'release_year' => 2025,
            ])
            ->assertStatus(422);
    }

    public function test_admin_cria_episodio_com_video_ref(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();

        $response = $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes", [
                'number' => 1,
                'title' => 'Episódio Piloto',
                'duration_minutes' => 45,
                'video_ref' => 'ep-video-id',
            ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.video_ref', 'ep-video-id')
            ->assertJsonPath('data.number', 1);
    }

    public function test_admin_lista_temporadas_com_episodios(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create(['number' => 1]);

        $this->actingAs($this->admin)
            ->getJson("/api/admin/contents/{$series->uuid}/seasons")
            ->assertStatus(200)
            ->assertJsonStructure(['data' => [['id', 'number', 'title', 'episodes']]]);
    }

    public function test_deletar_temporada_e_soft_delete_e_pode_ser_restaurada(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $this->actingAs($this->admin)
            ->deleteJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.deleted', true);

        // Soft delete: a linha continua no banco, só com deleted_at preenchido
        $this->assertSoftDeleted('seasons', ['uuid' => $season->uuid]);

        // Episódios não são tocados — só ficam inacessíveis enquanto a temporada
        // estiver deletada (season resolvida via resolveContent/resolveSeason)
        $this->assertDatabaseHas('episodes', ['uuid' => $episode->uuid, 'deleted_at' => null]);

        $this->actingAs($this->admin)
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes")
            ->assertStatus(404);

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/restore")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $season->uuid);

        $this->assertDatabaseHas('seasons', ['uuid' => $season->uuid, 'deleted_at' => null]);

        // Episódio volta a ficar acessível assim que a temporada é restaurada
        $this->actingAs($this->admin)
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes")
            ->assertStatus(200)
            ->assertJsonPath('data.0.id', $episode->uuid);
    }

    public function test_deletar_episodio_e_soft_delete_e_pode_ser_restaurado(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $this->actingAs($this->admin)
            ->deleteJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.deleted', true);

        $this->assertSoftDeleted('episodes', ['uuid' => $episode->uuid]);

        // Some da listagem padrão dos episódios ativos... mas segue visível no
        // index (que mostra trashed) e pode ser restaurado.
        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}/restore")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $episode->uuid);

        $this->assertDatabaseHas('episodes', ['uuid' => $episode->uuid, 'deleted_at' => null]);
    }

    public function test_nao_restaura_temporada_que_nao_esta_deletada(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/restore")
            ->assertStatus(404);
    }

    // ── Busca global de episódio (picker de "vincular a existente") ──────────

    public function test_busca_global_de_episodio_retorna_contexto_de_serie(): void
    {
        $series = Content::factory()->series()->create(['title' => 'Minha Série']);
        $season = Season::factory()->for($series)->create(['number' => 2]);
        $episode = Episode::factory()->for($season)->create(['number' => 5, 'title' => 'O Piloto Voa']);

        $this->actingAs($this->admin)
            ->getJson('/api/admin/episodes?search=Piloto')
            ->assertStatus(200)
            ->assertJsonPath('data.0.id', $episode->uuid)
            ->assertJsonPath('data.0.series_title', 'Minha Série')
            ->assertJsonPath('data.0.season_number', 2)
            ->assertJsonPath('data.0.number', 5);
    }

    public function test_busca_global_de_episodio_inclui_serie_nao_publicada(): void
    {
        $series = Content::factory()->series()->create(['title' => 'Rascunho', 'is_published' => false]);
        $season = Season::factory()->for($series)->create();
        Episode::factory()->for($season)->create(['title' => 'Episódio Rascunho']);

        $this->actingAs($this->admin)
            ->getJson('/api/admin/episodes?search=Rascunho')
            ->assertStatus(200)
            ->assertJsonPath('data.0.series_title', 'Rascunho');
    }

    public function test_busca_global_de_episodio_filtra_por_canal(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'canal-b']);

        $serieDoMeuCanal = Content::factory()->series()->create(['title' => 'Jerusa Defende']);
        $seasonDoMeuCanal = Season::factory()->for($serieDoMeuCanal)->create(['canal_id' => $this->defaultCanal->id]);
        Episode::factory()->for($seasonDoMeuCanal)->create(['canal_id' => $this->defaultCanal->id, 'title' => 'Episódio do meu canal']);

        $serieDoOutroCanal = Content::withoutGlobalScope(PublishedScope::class)
            ->newModelInstance(Content::factory()->series()->make(['title' => 'Série de outro canal'])->toArray());
        $serieDoOutroCanal->canal_id = $outroCanal->id;
        $serieDoOutroCanal->save();
        $seasonDoOutroCanal = Season::factory()->for($serieDoOutroCanal)->create(['canal_id' => $outroCanal->id]);
        Episode::factory()->for($seasonDoOutroCanal)->create(['canal_id' => $outroCanal->id, 'title' => 'Episódio de outro canal']);

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/episodes?search=Epis%C3%B3dio&canal='.$this->defaultCanal->uuid);

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Episódio do meu canal', $titles->all());
        $this->assertNotContains('Episódio de outro canal', $titles->all());
    }

    public function test_busca_global_de_episodio_vazia_sem_termo_de_busca(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        Episode::factory()->for($season)->create();

        $this->actingAs($this->admin)
            ->getJson('/api/admin/episodes')
            ->assertStatus(200)
            ->assertJsonCount(0, 'data');
    }

    public function test_usuario_nao_admin_nao_busca_episodios(): void
    {
        $viewer = User::factory()->create();

        $this->actingAs($viewer)
            ->getJson('/api/admin/episodes?search=x')
            ->assertStatus(403);
    }
}
