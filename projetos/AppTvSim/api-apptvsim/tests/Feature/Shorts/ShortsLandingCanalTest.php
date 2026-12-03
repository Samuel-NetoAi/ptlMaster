<?php

namespace Tests\Feature\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Formato novo do link de landing, com o slug do canal — ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Deep link. Complementa
 * ShortsLandingPageTest (formato antigo, sem canal — continua funcionando).
 */
class ShortsLandingCanalTest extends TestCase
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

    public function test_slug_correto_mostra_og_tags(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'duration_minutes' => 1,
            'video_ref' => 'guid-canal-landing',
            'title' => 'Short com canal',
            'canal_id' => $this->defaultCanal->id,
        ]);

        $response = $this->getLandingPage("/c/{$this->defaultCanal->slug}/shorts/{$short->uuid}");

        $response->assertStatus(200);
        $response->assertSee('Short com canal', false);
        $response->assertSee("/c/{$this->defaultCanal->slug}/shorts/{$short->uuid}", false);
    }

    public function test_slug_de_outro_canal_retorna_404(): void
    {
        $outroCanal = Canal::factory()->create(['slug' => 'outro-canal-landing']);
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id]);

        $this->getLandingPage("/c/{$outroCanal->slug}/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_slug_inexistente_retorna_404(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id]);

        $this->getLandingPage("/c/nao-existe/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_slug_de_canal_inativo_retorna_404(): void
    {
        $canalInativo = Canal::factory()->inactive()->create(['slug' => 'inativo-landing']);
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $canalInativo->id]);

        $this->getLandingPage("/c/{$canalInativo->slug}/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_conteudo_nao_publicado_retorna_404_mesmo_com_slug_certo(): void
    {
        $short = Content::factory()->create([
            'type' => 'short',
            'is_published' => false,
            'canal_id' => $this->defaultCanal->id,
        ]);

        $this->getLandingPage("/c/{$this->defaultCanal->slug}/shorts/{$short->uuid}")
            ->assertStatus(404);
    }

    public function test_link_antigo_sem_canal_continua_funcionando(): void
    {
        $short = Content::factory()->create(['type' => 'short', 'canal_id' => $this->defaultCanal->id]);

        $this->getLandingPage("/shorts/{$short->uuid}")->assertStatus(200);
    }

    public function test_mostra_marca_do_canal_dono_do_short_nao_da_tv_sim(): void
    {
        $canalParceiro = Canal::factory()->create([
            'slug' => 'parceiro-landing-canal',
            'name' => 'Canal Parceiro Teste',
            'color' => '#18C98B',
        ]);
        $short = Content::factory()->create([
            'type' => 'short',
            'canal_id' => $canalParceiro->id,
        ]);

        $response = $this->getLandingPage("/c/{$canalParceiro->slug}/shorts/{$short->uuid}");

        $response->assertStatus(200);
        $response->assertSee('Canal Parceiro Teste', false);
        $response->assertSee('#18C98B', false);
        $response->assertDontSee('TV Sim Brasil', false);
        $response->assertDontSee('TV SIM Brasil', false);
    }
}
