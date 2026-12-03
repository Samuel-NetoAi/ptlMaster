<?php

namespace Tests\Feature\Api\Schedule;

use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Horario;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ScheduleTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->user = User::factory()->create();
    }

    public function test_retorna_a_grade_do_canal_atual(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'type' => 'comercial',
            'day_of_week' => 1, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $response->assertStatus(200);
        $this->assertCount(1, $response->json('data'));
    }

    public function test_nao_retorna_grade_de_outro_canal(): void
    {
        $canalB = Canal::factory()->create(['slug' => 'canal-b']);
        Horario::factory()->create([
            'canal_id' => $canalB->id, 'type' => 'comercial',
            'day_of_week' => 1, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $this->assertEmpty($response->json('data'));
    }

    public function test_rota_publica_espelha_a_autenticada(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'type' => 'comercial',
            'day_of_week' => 1, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);

        $response = $this->getJson('/api/public/schedule');

        $response->assertStatus(200);
        $this->assertCount(1, $response->json('data'));
    }

    public function test_preserva_segundos_do_fim_calculado(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '10:00:00',
            'end_time' => '10:30:13',
        ]);

        $this->actingAs($this->user)->getJson('/api/schedule')
            ->assertStatus(200)
            ->assertJsonPath('data.0.start_time', '10:00')
            ->assertJsonPath('data.0.end_time', '10:30:13');
    }

    public function test_bloco_inativo_nao_aparece(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'type' => 'comercial', 'is_active' => false,
            'day_of_week' => 1, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $this->assertEmpty($response->json('data'));
    }

    public function test_conteudo_despublicado_some_da_grade(): void
    {
        $filme = Content::withoutGlobalScope(PublishedScope::class)
            ->create(Content::factory()->movie()->make(['is_published' => false])->toArray());
        Horario::factory()->conteudo($filme)->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '22:00',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $this->assertEmpty($response->json('data'));
    }

    public function test_episodio_de_conteudo_despublicado_some_da_grade(): void
    {
        $serie = Content::withoutGlobalScope(PublishedScope::class)
            ->create(Content::factory()->series()->make(['is_published' => false])->toArray());
        $season = Season::factory()->for($serie)->create(['canal_id' => $this->defaultCanal->id]);
        $episode = Episode::factory()->for($season)->create(['canal_id' => $this->defaultCanal->id]);
        Horario::factory()->episodio($episode)->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '19:00', 'end_time' => '20:00',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $this->assertEmpty($response->json('data'));
    }

    public function test_conteudo_publicado_aparece_e_nao_expoe_video_ref(): void
    {
        $filme = Content::factory()->movie()->create(['title' => 'Cinema Especial', 'video_ref' => 'segredo-123']);
        Horario::factory()->conteudo($filme)->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '22:00',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $response->assertJsonPath('data.0.content.title', 'Cinema Especial');
        $this->assertArrayNotHasKey('video_ref', $response->json('data.0.content'));
    }

    public function test_episodio_expoe_o_content_id_necessario_para_playback(): void
    {
        $serie = Content::factory()->series()->create(['title' => 'Jerusa Defende']);
        $season = Season::factory()->for($serie)->create([
            'canal_id' => $this->defaultCanal->id,
            'number' => 1,
        ]);
        $episode = Episode::factory()->for($season)->create([
            'canal_id' => $this->defaultCanal->id,
            'number' => 5,
        ]);
        Horario::factory()->episodio($episode)->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '19:00',
            'end_time' => '20:00',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule');

        $response
            ->assertOk()
            ->assertJsonPath('data.0.episode.id', $episode->uuid)
            ->assertJsonPath('data.0.episode.content_id', $serie->uuid)
            ->assertJsonPath('data.0.episode.series_title', 'Jerusa Defende')
            ->assertJsonPath('data.0.episode.season_number', 1);
    }

    public function test_filtra_por_dia_da_semana(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'type' => 'comercial',
            'day_of_week' => 1, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'type' => 'comercial',
            'day_of_week' => 3, 'start_time' => '10:00', 'end_time' => '10:15',
        ]);

        $response = $this->actingAs($this->user)->getJson('/api/schedule?day=3');

        $data = $response->json('data');
        $this->assertCount(1, $data);
        $this->assertEquals(3, $data[0]['day_of_week']);
    }
}
