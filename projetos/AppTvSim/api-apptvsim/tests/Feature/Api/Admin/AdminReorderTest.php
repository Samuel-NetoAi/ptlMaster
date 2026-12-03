<?php

namespace Tests\Feature\Api\Admin;

use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminReorderTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $viewer;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        $this->viewer = User::factory()->create();
    }

    // ── Seasons ──────────────────────────────────────────────────────────────

    public function test_reorder_seasons_atualiza_display_order(): void
    {
        $series = Content::factory()->series()->create();

        $s1 = Season::factory()->for($series)->create(['number' => 1, 'display_order' => 10]);
        $s2 = Season::factory()->for($series)->create(['number' => 2, 'display_order' => 20]);
        $s3 = Season::factory()->for($series)->create(['number' => 3, 'display_order' => 30]);

        // Inverte a ordem: s3, s1, s2
        $response = $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/reorder", [
                'ids' => [$s3->uuid, $s1->uuid, $s2->uuid],
            ]);

        $response->assertStatus(200);

        $this->assertDatabaseHas('seasons', ['uuid' => $s3->uuid, 'display_order' => 10]);
        $this->assertDatabaseHas('seasons', ['uuid' => $s1->uuid, 'display_order' => 20]);
        $this->assertDatabaseHas('seasons', ['uuid' => $s2->uuid, 'display_order' => 30]);
    }

    public function test_reorder_seasons_retorna_lista_na_nova_ordem(): void
    {
        $series = Content::factory()->series()->create();

        $s1 = Season::factory()->for($series)->create(['number' => 1, 'display_order' => 10]);
        $s2 = Season::factory()->for($series)->create(['number' => 2, 'display_order' => 20]);

        $response = $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/reorder", [
                'ids' => [$s2->uuid, $s1->uuid],
            ]);

        $response->assertStatus(200);

        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertEquals([$s2->uuid, $s1->uuid], $ids);
    }

    public function test_reorder_seasons_rejeita_id_de_outra_serie(): void
    {
        $series1 = Content::factory()->series()->create();
        $series2 = Content::factory()->series()->create();

        $s1 = Season::factory()->for($series1)->create(['number' => 1]);
        $s2 = Season::factory()->for($series2)->create(['number' => 1]);

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series1->uuid}/seasons/reorder", [
                'ids' => [$s1->uuid, $s2->uuid],
            ])
            ->assertStatus(422);
    }

    public function test_reorder_seasons_sem_ids_retorna_422(): void
    {
        $series = Content::factory()->series()->create();

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/reorder", [])
            ->assertStatus(422);
    }

    // ── Episodes ─────────────────────────────────────────────────────────────

    public function test_reorder_episodes_atualiza_display_order(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();

        $e1 = Episode::factory()->for($season)->create(['number' => 1, 'display_order' => 10]);
        $e2 = Episode::factory()->for($season)->create(['number' => 2, 'display_order' => 20]);
        $e3 = Episode::factory()->for($season)->create(['number' => 3, 'display_order' => 30]);

        // Reordena: e3, e2, e1
        $response = $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/reorder", [
                'ids' => [$e3->uuid, $e2->uuid, $e1->uuid],
            ]);

        $response->assertStatus(200);

        $this->assertDatabaseHas('episodes', ['uuid' => $e3->uuid, 'display_order' => 10]);
        $this->assertDatabaseHas('episodes', ['uuid' => $e2->uuid, 'display_order' => 20]);
        $this->assertDatabaseHas('episodes', ['uuid' => $e1->uuid, 'display_order' => 30]);
    }

    public function test_reorder_episodes_retorna_lista_na_nova_ordem(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();

        $e1 = Episode::factory()->for($season)->create(['number' => 1, 'display_order' => 10]);
        $e2 = Episode::factory()->for($season)->create(['number' => 2, 'display_order' => 20]);

        $response = $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/reorder", [
                'ids' => [$e2->uuid, $e1->uuid],
            ]);

        $response->assertStatus(200);

        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertEquals([$e2->uuid, $e1->uuid], $ids);
    }

    public function test_reorder_episodes_rejeita_id_de_outra_temporada(): void
    {
        $series = Content::factory()->series()->create();
        $season1 = Season::factory()->for($series)->create(['number' => 1]);
        $season2 = Season::factory()->for($series)->create(['number' => 2]);

        $e1 = Episode::factory()->for($season1)->create(['number' => 1]);
        $e_outra = Episode::factory()->for($season2)->create(['number' => 1]);

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/{$season1->uuid}/episodes/reorder", [
                'ids' => [$e1->uuid, $e_outra->uuid],
            ])
            ->assertStatus(422);
    }

    // ── Ordem reflete no app público ─────────────────────────────────────────

    public function test_ordem_de_episodios_reflete_no_app(): void
    {
        $viewer = $this->viewer;
        $series = Content::factory()->series()->create(['is_published' => true]);
        $season = Season::factory()->for($series)->create();

        $e1 = Episode::factory()->for($season)->create(['number' => 1, 'display_order' => 10]);
        $e2 = Episode::factory()->for($season)->create(['number' => 2, 'display_order' => 20]);

        // Admin inverte a ordem
        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/reorder", [
                'ids' => [$e2->uuid, $e1->uuid],
            ])
            ->assertStatus(200);

        // App verifica que o detalhe público reflete a nova ordem
        $detail = $this->actingAs($viewer)
            ->getJson("/api/content/{$series->uuid}")
            ->assertStatus(200)
            ->json();

        $episodeIds = collect($detail['data']['seasons'][0]['episodes'])->pluck('id')->all();
        $this->assertEquals([$e2->uuid, $e1->uuid], $episodeIds);
    }

    public function test_ordem_de_temporadas_reflete_no_app(): void
    {
        $viewer = $this->viewer;
        $series = Content::factory()->series()->create(['is_published' => true]);

        $s1 = Season::factory()->for($series)->create(['number' => 1, 'display_order' => 10]);
        $s2 = Season::factory()->for($series)->create(['number' => 2, 'display_order' => 20]);

        // Admin coloca s2 primeiro
        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$series->uuid}/seasons/reorder", [
                'ids' => [$s2->uuid, $s1->uuid],
            ])
            ->assertStatus(200);

        $detail = $this->actingAs($viewer)
            ->getJson("/api/content/{$series->uuid}")
            ->assertStatus(200)
            ->json();

        $seasonIds = collect($detail['data']['seasons'])->pluck('id')->all();
        $this->assertEquals([$s2->uuid, $s1->uuid], $seasonIds);
    }

    // ── Critério de aceite completo ───────────────────────────────────────────

    public function test_criterio_aceite_serie_2_temporadas_5_episodios_cada(): void
    {
        // Admin cria a série
        $seriesResponse = $this->actingAs($this->admin)
            ->postJson('/api/admin/contents', [
                'title' => 'Arquivo Delta',
                'type' => 'series',
                'release_year' => 2025,
                'synopsis' => 'Uma série de suspense.',
                'canal' => $this->defaultCanal->uuid,
            ])
            ->assertStatus(201);

        $seriesUuid = $seriesResponse->json('data.id');

        // Cria 2 temporadas
        $seasonUuids = [];
        foreach ([1, 2] as $number) {
            $res = $this->actingAs($this->admin)
                ->postJson("/api/admin/contents/{$seriesUuid}/seasons", [
                    'number' => $number,
                    'title' => "Temporada {$number}",
                    'release_year' => 2025,
                ])
                ->assertStatus(201);

            $seasonUuids[$number] = $res->json('data.id');
        }

        // Cria 5 episódios em cada temporada
        foreach ($seasonUuids as $seasonUuid) {
            for ($ep = 1; $ep <= 5; $ep++) {
                $this->actingAs($this->admin)
                    ->postJson("/api/admin/contents/{$seriesUuid}/seasons/{$seasonUuid}/episodes", [
                        'number' => $ep,
                        'title' => "Episódio {$ep}",
                        'duration_minutes' => 45,
                        'video_ref' => "video-{$seasonUuid}-ep{$ep}",
                    ])
                    ->assertStatus(201);
            }
        }

        // Publica a série
        $this->actingAs($this->admin)
            ->patchJson("/api/admin/contents/{$seriesUuid}/publish")
            ->assertStatus(200);

        // App verifica estrutura completa
        $detail = $this->actingAs($this->viewer)
            ->getJson("/api/content/{$seriesUuid}")
            ->assertStatus(200)
            ->json();

        $this->assertEquals('Arquivo Delta', $detail['data']['title']);
        $this->assertCount(2, $detail['data']['seasons']);
        $this->assertCount(5, $detail['data']['seasons'][0]['episodes']);
        $this->assertCount(5, $detail['data']['seasons'][1]['episodes']);

        // Verifica que video_ref não vaza na rota pública (rota pública não expõe video_ref de episódio)
        $this->assertArrayNotHasKey('video_ref', $detail['data']['seasons'][0]['episodes'][0]);
    }

    // ── Show season / episode ─────────────────────────────────────────────────

    public function test_show_season_retorna_detalhe(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();

        $this->actingAs($this->admin)
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $season->uuid);
    }

    public function test_show_episode_retorna_detalhe(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create();

        $this->actingAs($this->admin)
            ->getJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.id', $episode->uuid);
    }

    // ── Partial update ────────────────────────────────────────────────────────

    public function test_update_parcial_season_apenas_titulo(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create(['number' => 1, 'title' => 'Título Original']);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}", [
                'title' => 'Título Novo',
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.title', 'Título Novo')
            ->assertJsonPath('data.number', 1);
    }

    public function test_update_parcial_episode_apenas_video_ref(): void
    {
        $series = Content::factory()->series()->create();
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create(['number' => 3]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/contents/{$series->uuid}/seasons/{$season->uuid}/episodes/{$episode->uuid}", [
                'video_ref' => 'novo-video-id',
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.video_ref', 'novo-video-id')
            ->assertJsonPath('data.number', 3);
    }
}
