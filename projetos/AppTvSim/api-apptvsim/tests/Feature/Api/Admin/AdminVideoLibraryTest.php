<?php

namespace Tests\Feature\Api\Admin;

use App\Contracts\Video\VideoLibraryProvider;
use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Season;
use App\Models\User;
use App\Services\PlayerTvSim\PlayerTvSimClient;
use App\Services\PlayerTvSim\PlayerTvSimVideoProvider;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AdminVideoLibraryTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
    }

    /**
     * Rebinda VideoLibraryProvider/VideoPlaybackProvider pro TV Sim Player
     * diretamente no container — não dá pra confiar em config(['video.provider' =>
     * 'player_tvsim']) porque VideoServiceProvider::register() já resolveu a
     * classe concreta no boot da aplicação, antes do teste rodar.
     */
    private function bindPlayerTvSim(): void
    {
        $provider = new PlayerTvSimVideoProvider(
            new PlayerTvSimClient('https://player.tvsimbrasil.com.br', 'test-key', true),
        );

        $this->app->bind(VideoLibraryProvider::class, fn () => $provider);
        $this->app->bind(VideoPlaybackProvider::class, fn () => $provider);
    }

    public function test_usuario_nao_admin_nao_acessa(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user)->getJson('/api/admin/videos')->assertStatus(403);
    }

    public function test_retorna_501_quando_provider_ativo_nao_suporta_biblioteca(): void
    {
        // player_tvsim (único provider hoje) sempre liga VideoLibraryProvider
        // — removemos o binding direto do container pra exercitar o caminho
        // defensivo do controller, já que não existe mais nenhum provider
        // real sem essa capacidade.
        unset($this->app[VideoLibraryProvider::class]);
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos')
            ->assertStatus(501)
            ->assertJsonPath('error.code', 'VIDEO_LIBRARY_UNAVAILABLE');
    }

    public function test_lista_biblioteca_e_marca_item_nao_organizado(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [[
                    'id' => 'v2', 'title' => 'Ep 2', 'status' => 'processing',
                ]],
            ], 200),
        ]);

        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos')
            ->assertStatus(200)
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.id', 'v2')
            ->assertJsonPath('data.0.status', 'processing')
            ->assertJsonPath('data.0.organized', false)
            ->assertJsonPath('data.0.linked_to', []);
    }

    public function test_marca_organizado_e_mapeia_campos_quando_vinculado_a_content(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [[
                    'id' => 'v1', 'title' => 'Ep 1', 'status' => 'ready',
                    'duration' => 100.5, 'width' => 1920, 'height' => 1080,
                    'urls' => ['poster' => 'https://player.tvsimbrasil.com.br/poster/v1.jpg'],
                    'created_at' => '2026-07-20T00:00:00Z',
                ]],
            ], 200),
        ]);

        $content = Content::factory()->movie()->create(['video_ref' => 'v1']);
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos')
            ->assertStatus(200)
            ->assertJsonPath('data.0.status', 'ready')
            ->assertJsonPath('data.0.duration_seconds', 100.5)
            ->assertJsonPath('data.0.width', 1920)
            ->assertJsonPath('data.0.poster_url', 'https://player.tvsimbrasil.com.br/poster/v1.jpg')
            ->assertJsonPath('data.0.created_at', '2026-07-20T00:00:00Z')
            ->assertJsonPath('data.0.organized', true)
            ->assertJsonPath('data.0.linked_to.0.type', 'content')
            ->assertJsonPath('data.0.linked_to.0.uuid', $content->uuid);
    }

    public function test_marca_organizado_quando_vinculado_a_episodio(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [['id' => 'ep-1', 'title' => 'Episódio', 'status' => 'ready']],
            ], 200),
        ]);

        $series = Content::factory()->create(['type' => 'series', 'video_ref' => null]);
        $season = Season::factory()->for($series)->create();
        $episode = Episode::factory()->for($season)->create(['video_ref' => 'ep-1']);
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos')
            ->assertJsonPath('data.0.organized', true)
            ->assertJsonPath('data.0.linked_to.0.type', 'episode')
            ->assertJsonPath('data.0.linked_to.0.uuid', $episode->uuid);
    }

    /**
     * Achado de baixa severidade da auditoria de multi-tenancy (2026-08-06):
     * um editor sem vínculo (admin_canal) ao canal do content lia título e
     * uuid de conteúdo alheio via `linked_to` — a biblioteca de vídeo em si é
     * cross-canal de propósito (lista o provider inteiro), mas o vínculo
     * exibido precisa respeitar o mesmo critério de leitura por canal do
     * resto do admin.
     */
    public function test_editor_sem_acesso_ao_canal_ve_vinculo_redigido(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [['id' => 'v1', 'title' => 'Ep 1', 'status' => 'ready']],
            ], 200),
        ]);

        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal']);
        $content = Content::factory()->movie()->create(['video_ref' => 'v1', 'canal_id' => $outroCanal->id]);

        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $this->actingAs($editor)->getJson('/api/admin/videos')
            ->assertStatus(200)
            ->assertJsonPath('data.0.organized', true)
            ->assertJsonPath('data.0.linked_to.0.restricted', true)
            ->assertJsonPath('data.0.linked_to.0.title', null)
            ->assertJsonPath('data.0.linked_to.0.uuid', null)
            ->assertJsonMissing(['title' => $content->title]);
    }

    public function test_editor_com_acesso_ao_canal_ve_vinculo_completo(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [['id' => 'v1', 'title' => 'Ep 1', 'status' => 'ready']],
            ], 200),
        ]);

        $content = Content::factory()->movie()->create(['video_ref' => 'v1', 'canal_id' => $this->defaultCanal->id]);

        $editor = User::factory()->editor()->create();
        $editor->canais()->attach($this->defaultCanal->id);

        $this->actingAs($editor)->getJson('/api/admin/videos')
            ->assertStatus(200)
            ->assertJsonPath('data.0.linked_to.0.uuid', $content->uuid)
            ->assertJsonPath('data.0.linked_to.0.title', $content->title);
    }

    public function test_video_vinculado_a_mais_de_um_registro_aparece_nos_dois(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response([
                'total' => 1,
                'items' => [['id' => 'shared', 'title' => 'Compartilhado', 'status' => 'ready']],
            ], 200),
        ]);

        Content::factory()->movie()->create(['video_ref' => 'shared']);
        $series = Content::factory()->create(['type' => 'series', 'video_ref' => null]);
        $season = Season::factory()->for($series)->create();
        Episode::factory()->for($season)->create(['video_ref' => 'shared']);
        $admin = User::factory()->admin()->create();

        $response = $this->actingAs($admin)->getJson('/api/admin/videos');

        $this->assertCount(2, $response->json('data.0.linked_to'));
    }

    public function test_traduz_pagina_para_offset_e_calcula_last_page(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response(['total' => 45, 'items' => []], 200),
        ]);

        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos?page=3&per_page=20')
            ->assertJsonPath('meta.current_page', 3)
            ->assertJsonPath('meta.per_page', 20)
            ->assertJsonPath('meta.total', 45)
            ->assertJsonPath('meta.last_page', 3);

        Http::assertSent(function (Request $request) {
            return str_contains($request->url(), 'offset=40')
                && str_contains($request->url(), 'limit=20');
        });
    }

    public function test_busca_repassa_o_termo_de_pesquisa(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos*' => Http::response(['total' => 0, 'items' => []], 200),
        ]);

        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos?search=piloto')->assertStatus(200);

        Http::assertSent(fn (Request $request) => str_contains($request->url(), 'q=piloto'));
    }

    public function test_preview_resolve_url_via_provider_ativo(): void
    {
        $this->bindPlayerTvSim();
        Http::fake([
            'player.tvsimbrasil.com.br/api/videos/some-id/playback-token' => Http::response([
                'urls' => ['hls' => 'https://player.tvsimbrasil.com.br/hls/some-id/master.m3u8?token=abc'],
            ], 200),
        ]);

        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)->getJson('/api/admin/videos/some-id/preview')
            ->assertStatus(200)
            ->assertJsonPath('data.preview_url', 'https://player.tvsimbrasil.com.br/hls/some-id/master.m3u8?token=abc');
    }
}
