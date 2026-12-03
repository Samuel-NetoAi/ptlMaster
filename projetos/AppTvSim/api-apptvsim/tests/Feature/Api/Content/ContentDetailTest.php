<?php

namespace Tests\Feature\Api\Content;

use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ContentDetailTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_detail_exposes_credits_and_registered_rating_reasons_without_inventing_them(): void
    {
        $content = Content::factory()->movie()->create([
            'cast' => ['Atriz'], 'director' => 'Diretora',
            'participants' => ['Participante'], 'producers' => ['Produtor'],
            'production_company' => 'Empresa', 'rating' => '14',
            'rating_descriptors' => ['Violência'], 'rating_reason' => 'Contém cenas de violência.',
        ]);
        $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}")
            ->assertOk()->assertJsonPath('data.cast', ['Atriz'])
            ->assertJsonPath('data.director', 'Diretora')
            ->assertJsonPath('data.participants', ['Participante'])
            ->assertJsonPath('data.producers', ['Produtor'])
            ->assertJsonPath('data.production_company', 'Empresa')
            ->assertJsonPath('data.rating_descriptors', ['Violência'])
            ->assertJsonPath('data.rating_reason', 'Contém cenas de violência.');
        $empty = Content::factory()->movie()->create();
        $this->actingAs($this->user)->getJson("/api/content/{$empty->uuid}")
            ->assertOk()->assertJsonPath('data.rating_descriptors', [])
            ->assertJsonPath('data.rating_reason', null)
            ->assertJsonPath('data.participants', []);
    }

    public function test_title_artwork_is_optional_and_belongs_to_the_selected_content(): void
    {
        $withArt = Content::factory()->movie()->create([
            'title_artwork_url' => 'https://example.com/program-title.png',
        ]);
        $withoutArt = Content::factory()->movie()->create();

        $this->actingAs($this->user)->getJson("/api/content/{$withArt->uuid}")
            ->assertOk()->assertJsonPath('data.title_artwork_url', 'https://example.com/program-title.png');
        $this->actingAs($this->user)->getJson("/api/content/{$withoutArt->uuid}")
            ->assertOk()->assertJsonPath('data.title_artwork_url', null);
    }

    public function test_retorna_detalhe_de_filme(): void
    {
        $content = Content::factory()->movie()->create([
            'synopsis' => 'Uma história emocionante.',
            'genres' => ['Drama', 'Ação'],
        ]);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonStructure([
                'data' => [
                    'id', 'title', 'type', 'hero_image_url', 'thumbnail_url',
                    'synopsis', 'release_year', 'is_premium', 'genres',
                    'duration_minutes', 'rating', 'seasons',
                ],
            ])
            ->assertJsonPath('data.type', 'movie')
            ->assertJsonPath('data.seasons', [])
            ->assertJsonPath('data.genres', ['Drama', 'Ação'])
            ->assertJsonPath('data.synopsis', 'Uma história emocionante.');
    }

    public function test_retorna_detalhe_de_serie_com_temporadas_e_episodios(): void
    {
        $content = Content::factory()->series()->create();
        $season = Season::factory()->for($content)->create(['number' => 1, 'display_order' => 10]);
        Episode::factory()->for($season)->create(['number' => 1, 'display_order' => 10]);
        Episode::factory()->for($season)->create(['number' => 2, 'display_order' => 20]);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'series')
            ->assertJsonCount(1, 'data.seasons')
            ->assertJsonCount(2, 'data.seasons.0.episodes')
            ->assertJsonPath('data.seasons.0.season_number', 1)
            ->assertJsonPath('data.seasons.0.episode_count', 2)
            ->assertJsonStructure([
                'data' => [
                    'seasons' => [
                        '*' => [
                            'id', 'season_number', 'episode_count', 'title', 'release_year',
                            'episodes' => [
                                '*' => ['id', 'number', 'title', 'synopsis', 'duration_minutes', 'thumbnail_url'],
                            ],
                        ],
                    ],
                ],
            ]);
    }

    public function test_retorna_detalhe_de_doc(): void
    {
        $content = Content::factory()->create(['type' => 'doc']);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'doc')
            ->assertJsonPath('data.seasons', []);
    }

    public function test_retorna_detalhe_de_short(): void
    {
        $content = Content::factory()->create(['type' => 'short']);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'short')
            ->assertJsonPath('data.seasons', []);
    }

    public function test_retorna_detalhe_de_minisserie_com_temporada(): void
    {
        $content = Content::factory()->create(['type' => 'miniseries']);
        $season = Season::factory()->for($content)->create([
            'title' => 'Temporada única',
        ]);
        Episode::factory()->for($season)->create(['number' => 1]);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'miniseries')
            ->assertJsonCount(1, 'data.seasons')
            ->assertJsonPath('data.seasons.0.title', 'Temporada única');
    }

    public function test_uuid_invalido_retorna_404(): void
    {
        $this->actingAs($this->user)
            ->getJson('/api/content/uuid-que-nao-existe')
            ->assertStatus(404);
    }

    public function test_sem_token_retorna_401(): void
    {
        $content = Content::factory()->create();

        $this->getJson("/api/content/{$content->uuid}")
            ->assertStatus(401)
            ->assertJsonPath('error.code', 'UNAUTHENTICATED');
    }

    public function test_genres_retornados_corretamente(): void
    {
        $content = Content::factory()->create(['genres' => ['Comédia', 'Romance']]);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.genres', ['Comédia', 'Romance']);
    }

    public function test_serie_sem_temporadas_retorna_seasons_vazio(): void
    {
        $content = Content::factory()->series()->create();

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.type', 'series')
            ->assertJsonPath('data.seasons', []);
    }

    public function test_temporadas_e_episodios_ordenados_por_display_order(): void
    {
        $content = Content::factory()->series()->create();

        $season2 = Season::factory()->for($content)->create(['number' => 2, 'title' => 'Temporada 2', 'display_order' => 20]);
        $season1 = Season::factory()->for($content)->create(['number' => 1, 'title' => 'Temporada 1', 'display_order' => 10]);

        Episode::factory()->for($season1)->create(['number' => 2, 'title' => 'Ep 2', 'display_order' => 20]);
        Episode::factory()->for($season1)->create(['number' => 1, 'title' => 'Ep 1', 'display_order' => 10]);

        $response = $this->actingAs($this->user)->getJson("/api/content/{$content->uuid}");

        $response->assertStatus(200)
            ->assertJsonPath('data.seasons.0.title', 'Temporada 1')
            ->assertJsonPath('data.seasons.0.season_number', 1)
            ->assertJsonPath('data.seasons.1.title', 'Temporada 2')
            ->assertJsonPath('data.seasons.1.season_number', 2)
            ->assertJsonPath('data.seasons.0.episodes.0.title', 'Ep 1')
            ->assertJsonPath('data.seasons.0.episodes.1.title', 'Ep 2');
    }
}
