<?php

namespace Tests\Feature\Api\Admin;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Horario;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Support\FakeVideoPlaybackProvider;
use Tests\TestCase;

class AdminHorarioCrudTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private Canal $canalB;

    private FakeVideoPlaybackProvider $videoProvider;

    protected function setUp(): void
    {
        parent::setUp();
        $this->admin = User::factory()->admin()->create();
        $this->canalB = Canal::factory()->create(['slug' => 'canal-b']);
        $this->videoProvider = new FakeVideoPlaybackProvider;
        $this->app->instance(VideoPlaybackProvider::class, $this->videoProvider);
    }

    // ── Leitura ──────────────────────────────────────────────────────────────

    public function test_index_exige_canal(): void
    {
        $this->actingAs($this->admin)->getJson('/api/admin/horarios')->assertStatus(422);
    }

    public function test_index_filtra_pelo_canal_e_ordena_por_dia_e_horario(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 2, 'start_time' => '10:00', 'end_time' => '11:00',
        ]);
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);
        Horario::factory()->create([
            'canal_id' => $this->canalB->id, 'day_of_week' => 1, 'start_time' => '08:00', 'end_time' => '09:00',
        ]);

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/horarios?canal='.$this->defaultCanal->uuid);

        $data = $response->json('data');
        $this->assertCount(2, $data);
        // segunda (1) 20h antes de terça (2) 10h
        $this->assertEquals(1, $data[0]['day_of_week']);
        $this->assertEquals('20:00', $data[0]['start_time']);
    }

    public function test_editor_sem_acesso_ao_canal_nao_le_a_grade(): void
    {
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)
            ->getJson('/api/admin/horarios?canal='.$this->canalB->uuid)
            ->assertStatus(404);
    }

    // ── Criação ──────────────────────────────────────────────────────────────

    public function test_admin_cria_bloco_comercial(): void
    {
        $response = $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '12:00',
            'end_time' => '12:15',
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.type', 'comercial')
            ->assertJsonPath('data.content', null)
            ->assertJsonPath('data.episode', null);
        $this->assertDatabaseHas('horarios', ['type' => 'comercial', 'canal_id' => $this->defaultCanal->id]);
    }

    public function test_admin_cria_bloco_de_conteudo_com_filme(): void
    {
        $filme = Content::factory()->movie()->create([
            'title' => 'Cinema Especial',
            'duration_minutes' => 999,
            'video_ref' => 'cinema-especial-video',
        ]);
        $this->videoProvider->durations['cinema-especial-video'] = 7200.4;

        $response = $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 3,
            'start_time' => '20:30',
            'content' => $filme->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.end_time', '22:30:01')
            ->assertJsonPath('data.content.title', 'Cinema Especial')
            ->assertJsonPath('data.episode', null);

        $this->assertDatabaseHas('horarios', [
            'content_id' => $filme->id,
            'start_time' => '20:30',
            'end_time' => '22:30:01',
        ]);
    }

    public function test_admin_cria_bloco_de_conteudo_com_episodio(): void
    {
        $serie = Content::factory()->series()->create(['title' => 'Jerusa Defende']);
        $season = Season::factory()->for($serie)->create(['canal_id' => $this->defaultCanal->id]);
        $episode = Episode::factory()->for($season)->create([
            'canal_id' => $this->defaultCanal->id,
            'number' => 5,
            'title' => 'Episódio 5',
            'duration_minutes' => 1,
            'video_ref' => 'episodio-5-video',
        ]);
        $this->videoProvider->durations['episodio-5-video'] = 9012.2;

        $response = $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '19:00',
            'episode' => $episode->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.end_time', '21:30:13')
            ->assertJsonPath('data.episode.title', 'Episódio 5')
            ->assertJsonPath('data.episode.content_id', $serie->uuid)
            ->assertJsonPath('data.episode.series_title', 'Jerusa Defende')
            ->assertJsonPath('data.content', null);
    }

    public function test_bloco_de_conteudo_nao_aceita_fim_informado_pelo_cliente(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-com-fim-manual']);
        $this->videoProvider->durations['video-com-fim-manual'] = 3600;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'end_time' => '11:00',
            'content' => $filme->uuid,
        ])->assertStatus(422)->assertJsonPath(
            'error.details.end_time.0',
            'O fim de um bloco de conteúdo é calculado automaticamente pela duração do vídeo.',
        );

        $this->assertDatabaseCount('horarios', 0);
        $this->assertSame(0, $this->videoProvider->metadataCalls);
    }

    public function test_bloco_comercial_continua_exigindo_fim_explicito(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '10:00',
        ])->assertStatus(422)->assertJsonPath(
            'error.details.end_time.0',
            'Informe o horário de término do bloco comercial.',
        );
    }

    public function test_conteudo_sem_video_vinculado_retorna_422(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => null]);

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(422)
            ->assertJsonPath('error.details.content.0', 'O conteúdo selecionado precisa ter um vídeo vinculado antes de entrar na grade.');

        $this->assertSame(0, $this->videoProvider->metadataCalls);
    }

    public function test_conteudo_sem_duracao_disponivel_no_provider_retorna_422(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-processando']);
        $this->videoProvider->durations['video-processando'] = null;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(422)
            ->assertJsonPath('error.details.content.0', 'A duração total do vídeo ainda não está disponível. Aguarde o processamento e tente novamente.');
    }

    public function test_falha_ao_consultar_provider_retorna_503_sem_gravar(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-indisponivel']);
        $this->videoProvider->failMetadataLookup = true;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(503)
            ->assertJsonPath('error.code', 'VIDEO_METADATA_UNAVAILABLE');

        $this->assertDatabaseCount('horarios', 0);
    }

    public function test_fim_calculado_exatamente_na_meia_noite_e_aceito(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-uma-hora']);
        $this->videoProvider->durations['video-uma-hora'] = 3600;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '23:00',
            'content' => $filme->uuid,
        ])->assertStatus(201)->assertJsonPath('data.end_time', '24:00');
    }

    public function test_video_que_ultrapassa_a_meia_noite_retorna_422(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-longo-demais']);
        $this->videoProvider->durations['video-longo-demais'] = 3600.1;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '23:00',
            'content' => $filme->uuid,
        ])->assertStatus(422)
            ->assertJsonPath('error.details.start_time.0', 'A duração do vídeo ultrapassa o fim do dia. Escolha um horário inicial anterior.');
    }

    public function test_sobreposicao_usa_o_fim_calculado_com_segundos(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '11:00:00',
            'end_time' => '11:30:00',
        ]);
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-uma-hora-fracionada']);
        $this->videoProvider->durations['video-uma-hora-fracionada'] = 3600.1;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(422);
    }

    public function test_bloco_adjacente_ao_fim_calculado_nao_sobrepoe(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '11:00:00',
            'end_time' => '11:30:00',
        ]);
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-uma-hora-exata']);
        $this->videoProvider->durations['video-uma-hora-exata'] = 3600;

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(201)->assertJsonPath('data.end_time', '11:00');
    }

    public function test_bloco_conteudo_sem_referencia_retorna_422(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
        ])->assertStatus(422);
    }

    public function test_bloco_conteudo_com_content_e_episode_ao_mesmo_tempo_retorna_422(): void
    {
        $filme = Content::factory()->movie()->create();
        $serie = Content::factory()->series()->create();
        $season = Season::factory()->for($serie)->create(['canal_id' => $this->defaultCanal->id]);
        $episode = Episode::factory()->for($season)->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
            'episode' => $episode->uuid,
        ])->assertStatus(422);
    }

    public function test_bloco_comercial_com_conteudo_retorna_422(): void
    {
        $filme = Content::factory()->movie()->create();

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'end_time' => '11:00',
            'content' => $filme->uuid,
        ])->assertStatus(422);
    }

    public function test_serie_nao_pode_ser_agendada_direto(): void
    {
        $serie = Content::factory()->series()->create();

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $serie->uuid,
        ])->assertStatus(422);
    }

    public function test_conteudo_de_outro_canal_retorna_422(): void
    {
        $filmeDoOutroCanal = Content::withoutGlobalScope(PublishedScope::class)
            ->newModelInstance(Content::factory()->movie()->make()->toArray());
        $filmeDoOutroCanal->canal_id = $this->canalB->id;
        $filmeDoOutroCanal->save();

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filmeDoOutroCanal->uuid,
        ])->assertStatus(422);
    }

    public function test_end_time_antes_do_start_time_retorna_422(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '11:00',
            'end_time' => '10:00',
        ])->assertStatus(422);
    }

    public function test_end_time_24h00_fecha_o_bloco_na_virada_do_dia(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '23:00',
            'end_time' => '24:00',
        ])->assertStatus(201)->assertJsonPath('data.end_time', '24:00');
    }

    public function test_start_time_24h00_e_invalido(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '24:00',
            'end_time' => '24:00',
        ])->assertStatus(422);
    }

    public function test_end_time_alem_de_24h00_e_invalido(): void
    {
        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '23:00',
            'end_time' => '24:30',
        ])->assertStatus(422);
    }

    public function test_sobreposicao_no_mesmo_canal_e_dia_retorna_422(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '20:30',
            'end_time' => '21:30',
        ])->assertStatus(422);
    }

    public function test_mesmo_horario_em_dia_diferente_nao_conflita(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);

        $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'comercial',
            'day_of_week' => 2,
            'start_time' => '20:00',
            'end_time' => '21:00',
        ])->assertStatus(201);
    }

    // ── Atualização ──────────────────────────────────────────────────────────

    public function test_admin_atualiza_horario_do_bloco(): void
    {
        $horario = Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['start_time' => '20:30', 'end_time' => '21:30'])
            ->assertStatus(200)
            ->assertJsonPath('data.start_time', '20:30');
    }

    public function test_alterar_inicio_de_conteudo_recalcula_o_fim(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-recalculo']);
        $this->videoProvider->durations['video-recalculo'] = 3600.1;

        $created = $this->actingAs($this->admin)->postJson('/api/admin/horarios', [
            'canal' => $this->defaultCanal->uuid,
            'type' => 'conteudo',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'content' => $filme->uuid,
        ])->assertStatus(201);

        $this->actingAs($this->admin)
            ->putJson('/api/admin/horarios/'.$created->json('data.id'), ['start_time' => '12:00'])
            ->assertStatus(200)
            ->assertJsonPath('data.end_time', '13:00:01');

        $this->assertSame(2, $this->videoProvider->metadataCalls);
    }

    public function test_alterar_apenas_atividade_de_conteudo_nao_consulta_provider(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-ja-calculado']);
        $horario = Horario::factory()->conteudo($filme)->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '10:00:00',
            'end_time' => '11:00:01',
        ]);
        $this->videoProvider->failMetadataLookup = true;

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['is_active' => false])
            ->assertStatus(200)
            ->assertJsonPath('data.is_active', false)
            ->assertJsonPath('data.end_time', '11:00:01');

        $this->assertSame(0, $this->videoProvider->metadataCalls);
    }

    public function test_update_de_conteudo_nao_aceita_alterar_apenas_o_fim(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-fim-protegido']);
        $horario = Horario::factory()->conteudo($filme)->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '10:00:00',
            'end_time' => '11:00:00',
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['end_time' => '12:00'])
            ->assertStatus(422)
            ->assertJsonPath('error.details.end_time.0', 'O fim de um bloco de conteúdo é calculado automaticamente pela duração do vídeo.');

        $this->assertDatabaseHas('horarios', ['id' => $horario->id, 'end_time' => '11:00:00']);
    }

    public function test_trocar_comercial_por_conteudo_calcula_o_fim(): void
    {
        $horario = Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '10:00:00',
            'end_time' => '10:15:00',
        ]);
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-novo-conteudo']);
        $this->videoProvider->durations['video-novo-conteudo'] = 1800.2;

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", [
                'type' => 'conteudo',
                'content' => $filme->uuid,
                'episode' => null,
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.type', 'conteudo')
            ->assertJsonPath('data.end_time', '10:30:01');
    }

    public function test_trocar_conteudo_por_comercial_exige_novo_fim(): void
    {
        $filme = Content::factory()->movie()->create(['video_ref' => 'video-antigo-conteudo']);
        $horario = Horario::factory()->conteudo($filme)->create([
            'canal_id' => $this->defaultCanal->id,
            'day_of_week' => 1,
            'start_time' => '10:00:00',
            'end_time' => '11:00:00',
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", [
                'type' => 'comercial',
                'content' => null,
                'episode' => null,
            ])
            ->assertStatus(422)
            ->assertJsonPath('error.details.end_time.0', 'Informe o horário de término do bloco comercial.');

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", [
                'type' => 'comercial',
                'end_time' => '10:20',
                'content' => null,
                'episode' => null,
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.type', 'comercial')
            ->assertJsonPath('data.end_time', '10:20');
    }

    public function test_update_nao_conflita_com_o_proprio_registro(): void
    {
        $horario = Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['is_active' => false])
            ->assertStatus(200)
            ->assertJsonPath('data.is_active', false);
    }

    public function test_update_detecta_sobreposicao_com_outro_bloco(): void
    {
        Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '08:00', 'end_time' => '09:00',
        ]);
        $horario = Horario::factory()->create([
            'canal_id' => $this->defaultCanal->id, 'day_of_week' => 1, 'start_time' => '20:00', 'end_time' => '21:00',
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['start_time' => '08:30', 'end_time' => '09:30'])
            ->assertStatus(422);
    }

    // ── Remoção ──────────────────────────────────────────────────────────────

    public function test_admin_remove_bloco(): void
    {
        $horario = Horario::factory()->create(['canal_id' => $this->defaultCanal->id]);

        $this->actingAs($this->admin)
            ->deleteJson("/api/admin/horarios/{$horario->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.deleted', true);

        $this->assertDatabaseMissing('horarios', ['uuid' => $horario->uuid]);
    }

    // ── Autorização por canal ────────────────────────────────────────────────

    public function test_editor_sem_acesso_ao_canal_nao_cria_bloco(): void
    {
        $editor = User::factory()->editor()->create();

        $this->actingAs($editor)->postJson('/api/admin/horarios', [
            'canal' => $this->canalB->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'end_time' => '11:00',
        ])->assertStatus(403);

        $this->assertDatabaseCount('horarios', 0);
    }

    public function test_editor_com_acesso_ao_canal_cria_bloco(): void
    {
        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->canalB->id);

        $this->actingAs($editor)->postJson('/api/admin/horarios', [
            'canal' => $this->canalB->uuid,
            'type' => 'comercial',
            'day_of_week' => 1,
            'start_time' => '10:00',
            'end_time' => '11:00',
        ])->assertStatus(201);
    }

    public function test_editor_sem_acesso_ao_canal_nao_atualiza_bloco_existente(): void
    {
        $editor = User::factory()->editor()->create();
        $horario = Horario::factory()->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->putJson("/api/admin/horarios/{$horario->uuid}", ['is_active' => false])
            ->assertStatus(403);
    }

    public function test_editor_sem_acesso_ao_canal_nao_remove_bloco_existente(): void
    {
        $editor = User::factory()->editor()->create();
        $horario = Horario::factory()->create(['canal_id' => $this->canalB->id]);

        $this->actingAs($editor)
            ->deleteJson("/api/admin/horarios/{$horario->uuid}")
            ->assertStatus(403);

        $this->assertDatabaseHas('horarios', ['uuid' => $horario->uuid]);
    }
}
