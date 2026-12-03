<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Canal;
use App\Models\Content;
use App\Support\CanalContext;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CatalogSearchRegressionTest extends TestCase
{
    use RefreshDatabase;

    public function test_short_words_full_titles_fragments_and_separators_are_searchable(): void
    {
        $cases = [
            'TE CONTO UAI EP1' => ['Te', 'conto', 'uai', 'Te Conto Uai', 'te conto', 'uai conto te', '  TE   CONTO   UAI  ', 'Te-Conto: Uai', 'cont'],
            'A Vida e o Mar' => ['A Vida e o Mar', 'vida e', 'o mar', 'mar vida'],
            'O Outro Lado' => ['O Outro Lado', 'o outro'],
            'The Office' => ['the', 'the office', 'office the'],
            'Law and Order' => ['and', 'law and order'],
            'UP' => ['up'],
            'IT' => ['it'],
            'SHARK TANK ep1' => ['shark tank', 'tank shark', 'shar tan'],
        ];
        foreach ($cases as $title => $queries) {
            $content = Content::factory()->create(['title' => $title]);
            foreach ($queries as $q) {
                $response = $this->getJson('/api/public/catalog/search?'.http_build_query(['q' => $q]))->assertOk();
                $this->assertContains($content->uuid, array_column($response->json('data'), 'id'), "Missing {$title} for {$q}");
            }
        }
    }

    public function test_every_word_is_required_and_unrelated_titles_are_not_returned(): void
    {
        Content::factory()->create(['title' => 'Conto de Natal']);
        Content::factory()->create(['title' => 'Uai Notícias']);
        $this->getJson('/api/public/catalog/search?q=conto%20uai')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_exact_title_and_prefix_outrank_incidental_substrings(): void
    {
        Content::factory()->create(['title' => 'Bastidores de Testes']);
        $prefix = Content::factory()->create(['title' => 'TE CONTO UAI EP1']);
        $exact = Content::factory()->create(['title' => 'Te']);
        $response = $this->getJson('/api/public/catalog/search?q=te')->assertOk();
        $this->assertSame([$exact->uuid, $prefix->uuid], array_slice(array_column($response->json('data'), 'id'), 0, 2));
    }

    public function test_empty_punctuation_and_sql_wildcards_do_not_match_entire_catalog(): void
    {
        Content::factory()->create(['title' => 'Programa publicado']);
        foreach (['', '   ', '%', '_', '*', '+++', '\\', '"'] as $q) {
            $this->getJson('/api/public/catalog/search?'.http_build_query(['q' => $q]))->assertOk()->assertJsonCount(0, 'data');
        }
    }

    public function test_fallback_preserves_channel_publication_and_deleted_filters(): void
    {
        $visible = Content::factory()->create(['title' => 'Te Conto Uai']);
        Content::factory()->create(['title' => 'Te Conto Uai privado', 'is_published' => false]);
        $deleted = Content::factory()->create(['title' => 'Te Conto Uai removido']);
        $deleted->delete();
        $canal = $this->defaultCanal;
        app(CanalContext::class)->set(Canal::factory()->create());
        Content::factory()->create(['title' => 'Te Conto Uai outro canal']);
        app(CanalContext::class)->set($canal);
        $this->getJson('/api/public/catalog/search?q=te%20conto')->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $visible->uuid);
    }

    public function test_mysql_handles_portuguese_accents_and_case(): void
    {
        if (config('database.default') !== 'mysql') {
            $this->markTestSkipped('Accent insensitive matching uses production MySQL collation.');
        }
        $content = Content::factory()->create(['title' => 'CORAÇÃO E AÇÃO']);
        foreach (['coração', 'coracao', 'acao', 'coração e ação', 'CORACAO E ACAO'] as $q) {
            $this->getJson('/api/public/catalog/search?'.http_build_query(['q' => $q]))->assertOk()->assertJsonPath('data.0.id', $content->uuid);
        }
    }
}
