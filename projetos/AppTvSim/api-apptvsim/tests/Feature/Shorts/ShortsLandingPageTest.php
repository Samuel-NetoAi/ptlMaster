<?php

namespace Tests\Feature\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ShortsLandingPageTest extends TestCase
{
    use RefreshDatabase;

    /**
     * ShortsLandingController vive em web.php, fora do grupo resolve.canal —
     * em produção o CanalContext nunca é setado pra essa rota, então
     * CanalScope é no-op no route-model-binding de Content (ver docblock de
     * ShortsLandingController::show()). TestCase::setUp() seta um
     * CanalContext global por conveniência da suíte (necessário pra criar
     * fixtures via factory sem canal_id explícito); sem limpar antes do
     * GET, um short de canal diferente do defaultCanal sumiria do binding
     * por engano — 404 de CanalScope, não da checagem de negócio que este
     * arquivo quer exercitar.
     */
    private function getLandingPage(string $uri)
    {
        app(CanalContext::class)->clear();

        return $this->get($uri);
    }

    public function test_short_publicado_mostra_og_tags_sem_token(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-landing',
            'title' => 'Short de teste',
            'synopsis' => 'Uma sinopse de teste.',
            'thumbnail_url' => 'https://cdn.tvsimbrasil.com.br/thumb.jpg',
        ]);

        $response = $this->getLandingPage("/shorts/{$short->uuid}");

        $response->assertStatus(200);
        $response->assertSee('og:title', false);
        $response->assertSee('Short de teste', false);
        $response->assertSee('Uma sinopse de teste.', false);
        $response->assertSee('https://cdn.tvsimbrasil.com.br/thumb.jpg', false);
    }

    /**
     * Blinda contra o mesmo tipo de vazamento corrigido em 6948ed8
     * (CommunityController::show sem checar visibilidade) — aqui a página é
     * pública de propósito, então quem não pode vazar é a URL de vídeo/stream,
     * não metadado.
     */
    public function test_pagina_publica_nunca_expoe_video_ref_ou_stream_url(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-secreto-nao-vazar',
        ]);

        $response = $this->getLandingPage("/shorts/{$short->uuid}");

        $response->assertStatus(200);
        $response->assertDontSee('guid-secreto-nao-vazar', false);
        $response->assertDontSee('.m3u8', false);
        $response->assertDontSee('video_ref', false);
    }

    public function test_short_nao_publicado_retorna_404(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-draft',
            'is_published' => false,
        ]);

        $this->getLandingPage("/shorts/{$short->uuid}")->assertStatus(404);
    }

    public function test_uuid_inexistente_retorna_404(): void
    {
        $this->getLandingPage('/shorts/00000000-0000-0000-0000-000000000000')->assertStatus(404);
    }

    public function test_uuid_de_filme_retorna_404(): void
    {
        $movie = Content::factory()->movie()->create();

        $this->getLandingPage("/shorts/{$movie->uuid}")->assertStatus(404);
    }

    /**
     * Link antigo (sem slug no path) usa route-model binding direto, que não
     * passa pelo CanalScope — sem essa checagem manual, um short de canal
     * desativado/tornado privado continuaria com metadado público acessível.
     */
    public function test_link_antigo_de_canal_inativo_retorna_404(): void
    {
        $canalInativo = Canal::factory()->inactive()->create(['slug' => 'inativo-landing-antigo']);
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $canalInativo->id]);

        $this->getLandingPage("/shorts/{$short->uuid}")->assertStatus(404);
    }

    public function test_link_antigo_de_canal_privado_retorna_404(): void
    {
        $canalPrivado = Canal::factory()->private()->create(['slug' => 'privado-landing-antigo']);
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $canalPrivado->id]);

        $this->getLandingPage("/shorts/{$short->uuid}")->assertStatus(404);
    }

    /**
     * A página é compartilhada por todo canal (não é um template exclusivo
     * da TV Sim) — precisa mostrar a marca de quem realmente é dona do
     * short, não "TV Sim Brasil" fixo (achado da varredura de conteúdo
     * hardcoded, 2026-08-11).
     */
    public function test_link_antigo_mostra_marca_do_canal_dono_do_short(): void
    {
        $canalParceiro = Canal::factory()->create([
            'slug' => 'parceiro-landing-antigo',
            'name' => 'Canal Parceiro Teste',
            'color' => '#C03AF3',
        ]);
        $short = Content::factory()->create([
            'type' => 'short',
            'canal_id' => $canalParceiro->id,
        ]);

        $response = $this->getLandingPage("/shorts/{$short->uuid}");

        $response->assertStatus(200);
        $response->assertSee('Canal Parceiro Teste', false);
        $response->assertSee('#C03AF3', false);
        $response->assertDontSee('TV Sim Brasil', false);
        $response->assertDontSee('TV SIM Brasil', false);
    }
}
