<?php

namespace Tests\Feature\Api\Admin;

use App\Contracts\Video\VideoUploadProvider;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Tests\Concerns\FakesPlayerTvSim;
use Tests\TestCase;

class AdminShortsTest extends TestCase
{
    use FakesPlayerTvSim, RefreshDatabase;

    private User $admin;

    private User $viewer;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePlayerTvSimPlaybackDefaults();
        $this->admin = User::factory()->admin()->create();
        $this->viewer = User::factory()->create();
    }

    // ── CRUD básico ───────────────────────────────────────────────────────────

    public function test_admin_cria_short_com_campos_minimos(): void
    {
        $response = $this->actingAs($this->admin)
            ->postJson('/api/admin/shorts', ['title' => 'Meu primeiro short', 'canal' => $this->defaultCanal->uuid]);

        $response->assertStatus(201)
            ->assertJsonPath('data.title', 'Meu primeiro short')
            ->assertJsonStructure(['data' => ['id', 'is_published', 'feed_order', 'video_ref']]);

        $this->assertDatabaseHas('contents', ['title' => 'Meu primeiro short', 'type' => 'short']);
    }

    public function test_admin_cria_short_com_hashtags_e_criador(): void
    {
        $response = $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Short com hashtags',
            'hashtags' => ['#tvsim', '#brasil', '#streaming'],
            'creator' => 'Canal Oficial',
            'canal' => $this->defaultCanal->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.hashtags', ['#tvsim', '#brasil', '#streaming'])
            ->assertJsonPath('data.creator', 'Canal Oficial');
    }

    public function test_admin_atualiza_short_parcialmente(): void
    {
        $short = $this->createShort(['title' => 'Título Original']);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/shorts/{$short->uuid}", ['title' => 'Título Novo'])
            ->assertStatus(200)
            ->assertJsonPath('data.title', 'Título Novo');
    }

    // ── Shorts não podem passar de 1080p ────────────────────────────────────

    public function test_admin_pode_criar_short_vinculando_video_ref_em_720p(): void
    {
        // Resolução abaixo de 1080p é aceita normalmente — só o teto é travado.
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 720, 'height' => 1280, 'duration' => 12, 'status' => 'ready'],
                200
            ),
        ]);

        $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Short em 720p',
            'canal' => $this->defaultCanal->uuid,
            'video_ref' => 'video-720p',
        ])->assertStatus(201);
    }

    public function test_admin_nao_pode_criar_short_vinculando_video_ref_em_4k(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 2160, 'height' => 3840, 'duration' => 12, 'status' => 'ready'],
                200
            ),
        ]);

        $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Short em 4K',
            'canal' => $this->defaultCanal->uuid,
            'video_ref' => 'video-4k',
        ])->assertStatus(422)->assertJsonPath('error.code', 'VALIDATION_ERROR');
    }

    public function test_admin_cria_short_vinculando_video_ref_em_1080p(): void
    {
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 1080, 'height' => 1920, 'duration' => 12, 'status' => 'ready'],
                200
            ),
        ]);

        $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Short em 1080p',
            'canal' => $this->defaultCanal->uuid,
            'video_ref' => 'video-1080p',
        ])->assertStatus(201);
    }

    public function test_admin_nao_pode_trocar_video_ref_do_short_para_acima_de_1080p(): void
    {
        $short = $this->createShort(['video_ref' => 'video-original-1080p']);

        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 1440, 'height' => 2560, 'duration' => 12, 'status' => 'ready'],
                200
            ),
        ]);

        $this->actingAs($this->admin)
            ->putJson("/api/admin/shorts/{$short->uuid}", ['video_ref' => 'video-2k'])
            ->assertStatus(422)
            ->assertJsonPath('error.code', 'VALIDATION_ERROR');

        $this->assertDatabaseHas('contents', ['uuid' => $short->uuid, 'video_ref' => 'video-original-1080p']);
    }

    public function test_admin_atualiza_short_sem_mexer_no_video_ref_nao_revalida_resolucao(): void
    {
        $short = $this->createShort(['video_ref' => 'video-original-1080p']);

        // Sem Http::fake para /api/videos/*: se o código tentasse revalidar a
        // resolução aqui, a chamada bateria em Http::preventStrayRequests()
        // e o teste falharia.
        $this->actingAs($this->admin)
            ->putJson("/api/admin/shorts/{$short->uuid}", ['title' => 'Outro título'])
            ->assertStatus(200)
            ->assertJsonPath('data.title', 'Outro título');
    }

    // ── Upload direto — downscale automático pra 1080p ──────────────────────

    public function test_admin_upload_short_4k_e_aceito_com_playback_reduzido_para_1080p(): void
    {
        $short = $this->createShort(['video_ref' => null]);
        $sourcePath = $this->generateSyntheticVideo(2160, 3840, 1.0);

        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 1080, 'height' => 1920, 'duration' => 1, 'status' => 'ready'],
                200
            ),
        ]);

        $capturedResolution = null;
        $this->mock(VideoUploadProvider::class, function ($mock) use (&$capturedResolution): void {
            $mock->shouldReceive('createAndUpload')
                ->once()
                ->andReturnUsing(function (string $absolutePath, string $title) use (&$capturedResolution) {
                    $capturedResolution = $this->probeResolution($absolutePath);

                    return 'video-ref-4k-reduzido';
                });
        });

        $response = $this->actingAs($this->admin)->post(
            "/api/admin/shorts/{$short->uuid}/video",
            ['video' => new UploadedFile($sourcePath, 'fonte-4k.mp4', 'video/mp4', null, true)]
        );

        unlink($sourcePath);

        $response->assertStatus(200)->assertJsonPath('data.video_ref', 'video-ref-4k-reduzido');

        $this->assertNotNull($capturedResolution, 'createAndUpload deveria ter recebido um arquivo válido pro ffprobe ler');
        $this->assertLessThanOrEqual(1920, max($capturedResolution), 'vídeo enviado ao provider deveria ter sido reduzido pra 1080p');
    }

    public function test_admin_upload_short_abaixo_de_1080p_nao_e_reprocessado(): void
    {
        $short = $this->createShort(['video_ref' => null]);
        $sourcePath = $this->generateSyntheticVideo(480, 854, 1.0);

        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/*' => Http::response(
                ['width' => 480, 'height' => 854, 'duration' => 1, 'status' => 'ready'],
                200
            ),
        ]);

        $capturedResolution = null;
        $this->mock(VideoUploadProvider::class, function ($mock) use (&$capturedResolution): void {
            $mock->shouldReceive('createAndUpload')
                ->once()
                ->andReturnUsing(function (string $absolutePath, string $title) use (&$capturedResolution) {
                    $capturedResolution = $this->probeResolution($absolutePath);

                    return 'video-ref-480p';
                });
        });

        $response = $this->actingAs($this->admin)->post(
            "/api/admin/shorts/{$short->uuid}/video",
            ['video' => new UploadedFile($sourcePath, 'fonte-480p.mp4', 'video/mp4', null, true)]
        );

        unlink($sourcePath);

        $response->assertStatus(200);
        $this->assertSame([480, 854], $capturedResolution, 'vídeo já abaixo de 1080p não deveria ser reprocessado');
    }

    private function generateSyntheticVideo(int $width, int $height, float $seconds): string
    {
        $path = sys_get_temp_dir().'/short-test-'.uniqid().'.mp4';

        shell_exec(sprintf(
            'ffmpeg -y -f lavfi -i %s -f lavfi -i sine=frequency=1000 -t %s -c:v libx264 -pix_fmt yuv420p -c:a aac %s 2>&1',
            escapeshellarg("testsrc=size={$width}x{$height}:rate=24"),
            escapeshellarg((string) $seconds),
            escapeshellarg($path)
        ));

        if (! is_file($path)) {
            $this->markTestSkipped('ffmpeg indisponível neste ambiente — não é possível gerar vídeo sintético de teste.');
        }

        return $path;
    }

    private function probeResolution(string $absolutePath): ?array
    {
        $probe = trim((string) shell_exec(
            'ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 '.escapeshellarg($absolutePath)
        ));

        if ($probe === '') {
            return null;
        }

        return array_map('intval', explode(',', $probe));
    }

    public function test_admin_deleta_short_soft(): void
    {
        $short = $this->createShort();

        $this->actingAs($this->admin)
            ->deleteJson("/api/admin/shorts/{$short->uuid}")
            ->assertStatus(200)
            ->assertJsonPath('data.deleted', true);

        $this->assertSoftDeleted('contents', ['uuid' => $short->uuid]);
    }

    public function test_admin_restaura_short_deletado(): void
    {
        $short = $this->createShort();
        $short->delete();

        $this->actingAs($this->admin)
            ->postJson("/api/admin/shorts/{$short->uuid}/restore")
            ->assertStatus(200);

        $this->assertDatabaseHas('contents', ['uuid' => $short->uuid, 'deleted_at' => null]);
    }

    // ── Ativar / desativar ────────────────────────────────────────────────────

    public function test_admin_ativa_short(): void
    {
        $short = $this->createShort(['is_published' => false]);

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/shorts/{$short->uuid}/activate")
            ->assertStatus(200)
            ->assertJsonPath('data.is_published', true);

        $this->assertDatabaseHas('contents', ['uuid' => $short->uuid, 'is_published' => true]);
    }

    public function test_admin_desativa_short(): void
    {
        $short = $this->createShort(['is_published' => true]);

        $this->actingAs($this->admin)
            ->patchJson("/api/admin/shorts/{$short->uuid}/deactivate")
            ->assertStatus(200)
            ->assertJsonPath('data.is_published', false);
    }

    public function test_short_desativado_nao_aparece_no_feed_publico(): void
    {
        $this->createShort(['title' => 'Visível', 'is_published' => true, 'feed_order' => 10]);
        $this->createShort(['title' => 'Oculto', 'is_published' => false, 'feed_order' => 20]);

        $response = $this->actingAs($this->viewer)->getJson('/api/shorts/feed');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Visível', $titles->all());
        $this->assertNotContains('Oculto', $titles->all());
    }

    // ── Reordenação ───────────────────────────────────────────────────────────

    public function test_reorder_atualiza_feed_order(): void
    {
        $s1 = $this->createShort(['feed_order' => 10]);
        $s2 = $this->createShort(['feed_order' => 20]);
        $s3 = $this->createShort(['feed_order' => 30]);

        $this->actingAs($this->admin)
            ->patchJson('/api/admin/shorts/reorder', [
                'ids' => [$s3->uuid, $s1->uuid, $s2->uuid],
            ])
            ->assertStatus(200)
            ->assertJsonPath('data.reordered', 3);

        $this->assertDatabaseHas('contents', ['uuid' => $s3->uuid, 'feed_order' => 10]);
        $this->assertDatabaseHas('contents', ['uuid' => $s1->uuid, 'feed_order' => 20]);
        $this->assertDatabaseHas('contents', ['uuid' => $s2->uuid, 'feed_order' => 30]);
    }

    public function test_reorder_rejeita_id_inexistente(): void
    {
        $this->actingAs($this->admin)
            ->patchJson('/api/admin/shorts/reorder', [
                'ids' => ['uuid-que-nao-existe'],
            ])
            ->assertStatus(422);
    }

    // ── Critério de aceite: shorts aparecem no app do mais recente pro mais antigo ──

    public function test_criterio_aceite_3_shorts_aparecem_do_mais_recente_pro_mais_antigo_no_app(): void
    {
        // Admin cria e ativa 3 shorts, um por dia (com vídeo: o feed só exibe
        // shorts com video_ref). A ordem do feed é por data de cadastro — não
        // existe mais ordenação manual no painel.
        $uuids = [];
        foreach (['Short A', 'Short B', 'Short C'] as $i => $title) {
            $this->travelTo(now()->addDays($i));
            $res = $this->actingAs($this->admin)
                ->postJson('/api/admin/shorts', [
                    'title' => $title,
                    'video_ref' => 'video-'.str_replace(' ', '-', strtolower($title)),
                    'canal' => $this->defaultCanal->uuid,
                ])
                ->assertStatus(201);
            $uuids[$title] = $res->json('data.id');

            $this->actingAs($this->admin)
                ->patchJson("/api/admin/shorts/{$uuids[$title]}/activate")
                ->assertStatus(200);
        }
        $this->travelBack();

        $ids = collect(
            $this->actingAs($this->viewer)->getJson('/api/shorts/feed')->assertStatus(200)->json('data')
        )->pluck('id')->all();

        // O último cadastrado (C) vem primeiro.
        $this->assertSame([$uuids['Short C'], $uuids['Short B'], $uuids['Short A']], array_slice($ids, 0, 3));

        // A listagem do painel segue a mesma ordem do app.
        $adminIds = collect(
            $this->actingAs($this->admin)->getJson('/api/admin/shorts?status=active')->assertStatus(200)->json('data')
        )->pluck('id')->all();
        $this->assertSame([$uuids['Short C'], $uuids['Short B'], $uuids['Short A']], array_slice($adminIds, 0, 3));
    }

    // ── Listagem admin com filtros ────────────────────────────────────────────

    public function test_listagem_filtra_por_status_active(): void
    {
        $this->createShort(['title' => 'Ativo', 'is_published' => true]);
        $this->createShort(['title' => 'Inativo', 'is_published' => false]);

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/shorts?status=active');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Ativo', $titles->all());
        $this->assertNotContains('Inativo', $titles->all());
    }

    public function test_listagem_filtra_por_busca(): void
    {
        $this->createShort(['title' => 'Bastidores']);
        $this->createShort(['title' => 'Trecho Rápido']);

        $response = $this->actingAs($this->admin)
            ->getJson('/api/admin/shorts?search=Bastidores');

        $titles = collect($response->json('data'))->pluck('title');
        $this->assertContains('Bastidores', $titles->all());
        $this->assertNotContains('Trecho Rápido', $titles->all());
    }

    // ── Feed com feed_order ───────────────────────────────────────────────────

    public function test_feed_publico_respeita_feed_order(): void
    {
        // Cria com feed_order explícito para garantir ordem independente de criação
        $s1 = $this->createShort(['title' => 'Segundo', 'is_published' => true, 'feed_order' => 20]);
        $s2 = $this->createShort(['title' => 'Primeiro', 'is_published' => true, 'feed_order' => 10]);

        $response = $this->actingAs($this->viewer)->getJson('/api/shorts/feed');

        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertEquals($s2->uuid, $ids[0]);
        $this->assertEquals($s1->uuid, $ids[1]);
    }

    public function test_feed_publico_inclui_hashtags_e_creator(): void
    {
        $this->createShort([
            'is_published' => true,
            'hashtags' => ['#tv', '#sim'],
            'creator' => 'TV SIM',
            'feed_order' => 10,
        ]);

        $response = $this->actingAs($this->viewer)->getJson('/api/shorts/feed');

        $item = $response->json('data.0');
        $this->assertEquals(['#tv', '#sim'], $item['hashtags']);
        $this->assertEquals('TV SIM', $item['creator']);
    }

    // ── Upload de thumbnail ───────────────────────────────────────────────────

    public function test_upload_thumbnail_short_valido(): void
    {
        Storage::fake('public');
        $short = $this->createShort();
        $file = UploadedFile::fake()->image('thumb.jpg', 360, 640);

        $this->actingAs($this->admin)
            ->postJson("/api/admin/shorts/{$short->uuid}/thumbnail", ['image' => $file])
            ->assertStatus(200)
            ->assertJsonStructure(['data' => ['thumbnail_url']]);
    }

    public function test_upload_thumbnail_arquivo_invalido_retorna_422(): void
    {
        $short = $this->createShort();
        $file = UploadedFile::fake()->create('roteiro.pdf', 200, 'application/pdf');

        $this->actingAs($this->admin)
            ->postJson("/api/admin/shorts/{$short->uuid}/thumbnail", ['image' => $file])
            ->assertStatus(422);
    }

    // ── Preview ───────────────────────────────────────────────────────────────

    public function test_preview_retorna_stream_url_mesmo_inativo(): void
    {
        $short = $this->createShort(['is_published' => false, 'video_ref' => null]);

        $this->actingAs($this->admin)
            ->getJson("/api/admin/shorts/{$short->uuid}/preview")
            ->assertStatus(200)
            ->assertJsonStructure(['data' => ['id', 'stream_url', 'video_status']])
            ->assertJsonPath('data.stream_url', null);
    }

    // ── Autenticação ──────────────────────────────────────────────────────────

    public function test_usuario_nao_admin_nao_acessa_shorts_admin(): void
    {
        $this->actingAs($this->viewer)
            ->getJson('/api/admin/shorts')
            ->assertStatus(403);
    }

    // ── Conteúdo relacionado (botão "Play" do rail do Explorar) ────────────────

    public function test_admin_cria_short_com_conteudo_relacionado(): void
    {
        $filme = Content::factory()->movie()->create(['title' => 'Filme Completo']);

        $response = $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Cena do filme',
            'canal' => $this->defaultCanal->uuid,
            'related_content' => $filme->uuid,
        ]);

        $response->assertStatus(201)
            ->assertJsonPath('data.related_content.id', $filme->uuid)
            ->assertJsonPath('data.related_content.title', 'Filme Completo');
        $this->assertDatabaseHas('contents', [
            'title' => 'Cena do filme',
            'related_content_id' => $filme->id,
        ]);
    }

    public function test_admin_desvincula_conteudo_relacionado_enviando_null(): void
    {
        $filme = Content::factory()->movie()->create();
        $short = $this->createShort(['related_content_id' => $filme->id]);

        $response = $this->actingAs($this->admin)
            ->putJson("/api/admin/shorts/{$short->uuid}", ['related_content' => null]);

        $response->assertStatus(200)->assertJsonPath('data.related_content', null);
        $this->assertDatabaseHas('contents', ['id' => $short->id, 'related_content_id' => null]);
    }

    public function test_admin_nao_vincula_conteudo_relacionado_de_outro_canal(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal-conteudo']);
        $filmeDeOutroCanal = Content::factory()->movie()->create(['canal_id' => $outroCanal->id]);

        $response = $this->actingAs($this->admin)->postJson('/api/admin/shorts', [
            'title' => 'Tentativa cross-canal',
            'canal' => $this->defaultCanal->uuid,
            'related_content' => $filmeDeOutroCanal->uuid,
        ]);

        $response->assertStatus(422)->assertJsonPath('error.code', 'VALIDATION_ERROR');
        $this->assertDatabaseMissing('contents', ['title' => 'Tentativa cross-canal']);
    }

    // ── Filtro de canal (achado de baixa severidade da auditoria, 2026-08-06) ──

    public function test_filtra_listagem_por_canal(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $this->createShort(['title' => 'Do canal padrão']);
        // createShort() usa Content::create() (não a factory), que respeita
        // $fillable — canal_id não é mass-assignable, então precisa ser
        // atribuído por fora, direto via factory->create(), senão herdaria o
        // CanalContext ambiente do teste (o canal default).
        Content::factory()->create([
            'type' => 'short',
            'title' => 'Do outro canal',
            'video_ref' => 'video-'.uniqid(),
            'is_published' => true,
            'canal_id' => $outroCanal->id,
        ]);

        $response = $this->actingAs($this->admin)->getJson('/api/admin/shorts?canal='.$outroCanal->uuid);

        $titles = collect($response->json('data'))->pluck('title')->all();
        $this->assertEquals(['Do outro canal'], $titles);
    }

    // ── Helper ────────────────────────────────────────────────────────────────

    private function createShort(array $attributes = []): Content
    {
        // Por padrão o short tem vídeo: o feed público só exibe shorts com
        // video_ref preenchido. Testes de preview sobrescrevem para null.
        $defaults = [
            'type' => 'short',
            'release_year' => 2025,
            'is_published' => true,
            'video_ref' => 'video-'.uniqid(),
        ];

        return Content::withoutGlobalScope(PublishedScope::class)
            ->create(
                Content::factory()->make(array_merge($defaults, $attributes))->toArray()
            );
    }
}
