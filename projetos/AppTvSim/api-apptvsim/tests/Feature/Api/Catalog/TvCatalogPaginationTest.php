<?php

namespace Tests\Feature\Api\Catalog;

use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class TvCatalogPaginationTest extends TestCase
{
    use RefreshDatabase;

    public function test_catalogo_paginado_alcanca_todos_os_titulos_sem_depender_de_destaques(): void
    {
        Http::preventStrayRequests();
        $user = User::factory()->create();
        $items = Content::factory()->movie()->count(7)->create();
        Content::factory()->movie()->create(['is_published' => false]);
        $this->actingAs($user);
        $seen = [];
        $cursor = null;
        for ($page = 0; $page < 10; $page++) {
            $query = ['type' => 'movie', 'paginate' => 1, 'limit' => 2];
            if ($cursor !== null) {
                $query['cursor'] = $cursor;
            }
            $response = $this->getJson('/api/catalog?'.http_build_query($query))->assertOk();
            $seen = array_merge($seen, array_column($response->json('data'), 'id'));
            if (! $response->json('meta.has_more')) {
                break;
            }
            $cursor = $response->json('meta.next_cursor');
            $this->assertNotEmpty($cursor);
        }
        $this->assertCount(7, $seen);
        $this->assertCount(7, array_unique($seen));
        $this->assertEqualsCanonicalizing($items->pluck('uuid')->all(), $seen);
    }
}
