<?php

namespace Tests\Feature\Api\Catalog;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Models\Category;
use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Mockery;
use Tests\TestCase;

class TvMetadataOnlyTest extends TestCase
{
    use RefreshDatabase;

    public function test_ott_catalog_survives_unavailable_player_without_contacting_it(): void
    {
        $provider = Mockery::mock(VideoPlaybackProvider::class);
        $provider->shouldNotReceive('resolvePreviewUrl');
        $this->app->instance(VideoPlaybackProvider::class, $provider);
        $movie = Content::factory()->movie()->create([
            'title' => 'Amostra autorizada', 'video_ref' => 'private-video',
            'thumbnail_url' => 'https://images.example.test/cover.jpg',
        ]);
        $category = Category::factory()->create();
        $category->contents()->attach($movie->id);
        $this->actingAs(User::factory()->create());

        foreach ([
            '/api/catalog', '/api/catalog?type=movie&paginate=1',
            '/api/catalog/new-releases', '/api/catalog/trending',
            '/api/catalog/search?q=Amostra', '/api/catalog/category/'.$category->slug,
        ] as $path) {
            $response = $this->getJson($path.(str_contains($path, '?') ? '&' : '?').'include_previews=0')->assertOk();
            $items = $response->json('data');
            if ($path === '/api/catalog') {
                $items = array_merge(...array_column($items, 'items'));
            }
            $this->assertNotEmpty($items, $path);
            $this->assertSame($movie->uuid, $items[0]['id']);
            $this->assertNull($items[0]['preview_url']);
            $this->assertSame('https://images.example.test/cover.jpg', $items[0]['thumbnail_url']);
        }
    }

    public function test_existing_mobile_request_keeps_preview_contract(): void
    {
        $movie = Content::factory()->movie()->create(['video_ref' => 'private-video']);
        $provider = Mockery::mock(VideoPlaybackProvider::class);
        $provider->shouldReceive('resolvePreviewUrl')->once()->with('private-video', 'movie')->andReturn('https://media.example.test/preview');
        $this->app->instance(VideoPlaybackProvider::class, $provider);
        $this->actingAs(User::factory()->create())->getJson('/api/catalog?type=movie')
            ->assertOk()->assertJsonPath('data.0.id', $movie->uuid)
            ->assertJsonPath('data.0.preview_url', 'https://media.example.test/preview');
    }
}
