<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Canal;
use App\Models\Content;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PublicCatalogTest extends TestCase
{
    use RefreshDatabase;

    public function test_visitante_recebe_capa_oficial_do_canal_publicado(): void
    {
        $partner = Canal::factory()->create(['slug' => 'parceiro-capas']);
        app(CanalContext::class)->set($partner);
        $content = Content::factory()->movie()->create([
            'title' => 'Programa com capa oficial',
            'thumbnail_url' => 'contents/capa-oficial.webp',
            'banner_url' => 'contents/banner-oficial.webp',
            'release_year' => 2026,
        ]);

        $this->getJson('/api/public/catalog/trending', ['X-Canal' => $partner->uuid])
            ->assertOk()
            ->assertJsonPath('data.0.id', $content->uuid)
            ->assertJsonPath('data.0.banner_url', $content->banner_url)
            ->assertJsonPath('data.0.title', 'Programa com capa oficial')
            ->assertJsonPath('data.0.thumbnail_url', url('/storage/contents/capa-oficial.webp'));
    }

    public function test_catalogo_publico_continua_isolado_por_canal(): void
    {
        $partner = Canal::factory()->create(['slug' => 'parceiro-visivel']);
        app(CanalContext::class)->set($partner);
        $visible = Content::factory()->movie()->create();

        $other = Canal::factory()->create(['slug' => 'parceiro-alheio']);
        app(CanalContext::class)->set($other);
        $hidden = Content::factory()->movie()->create();

        $response = $this->getJson(
            '/api/public/catalog/trending',
            ['X-Canal' => $partner->uuid],
        )->assertOk();

        $ids = collect($response->json('data'))->pluck('id')->all();
        $this->assertContains($visible->uuid, $ids);
        $this->assertNotContains($hidden->uuid, $ids);
    }

    public function test_visitante_pode_abrir_detalhes_sem_receber_dados_pessoais(): void
    {
        $partner = Canal::factory()->create(['slug' => 'parceiro-detalhes']);
        app(CanalContext::class)->set($partner);
        $content = Content::factory()->series()->create();

        $this->getJson(
            "/api/public/content/{$content->uuid}",
            ['X-Canal' => $partner->uuid],
        )
            ->assertOk()
            ->assertJsonPath('data.id', $content->uuid)
            ->assertJsonPath('data.in_watchlist', false)
            ->assertJsonPath('data.user_progress', null);
    }
}
