<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Models\User;
use App\Models\WatchlistItem;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class ShortFavoritesTest extends TestCase
{
    use RefreshDatabase;

    public function test_save_remove_are_idempotent_and_private_not_likes(): void
    {
        $user = User::factory()->create();
        $short = Content::factory()->create(['type' => 'short']);
        for ($i = 0; $i < 2; $i++) {
            $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/favorite")->assertOk()->assertJsonPath('data.favorite', true);
        }
        $this->assertDatabaseCount('watchlist_items', 1);
        $this->assertDatabaseCount('short_likes', 0);
        $this->actingAs($user)->getJson('/api/shorts/favorites')->assertOk()->assertJsonPath('data.0', $short->uuid)->assertJsonPath('meta.favorites_version', 1);
        $this->actingAs($user)->getJson('/api/watchlist')->assertOk()->assertJsonPath('data', []);
        for ($i = 0; $i < 2; $i++) {
            $this->actingAs($user)->deleteJson("/api/shorts/{$short->uuid}/favorite")->assertOk()->assertJsonPath('data.favorite', false);
        }
        $this->assertDatabaseCount('watchlist_items', 0);
    }

    public function test_other_account_and_channel_do_not_inherit_or_remove_favorites(): void
    {
        $a = User::factory()->create();
        $b = User::factory()->create();
        $short = Content::factory()->create(['type' => 'short']);
        $otherCanal = Canal::factory()->create();
        $this->actingAs($a)->putJson("/api/shorts/{$short->uuid}/favorite")->assertOk();
        $this->actingAs($b)->getJson('/api/shorts/favorites')->assertOk()->assertJsonPath('data', []);
        $this->actingAs($b)->deleteJson("/api/shorts/{$short->uuid}/favorite")->assertOk();
        $this->actingAs($a)->getJson('/api/shorts/favorites', ['X-Canal' => $otherCanal->uuid])->assertOk()->assertJsonPath('data', []);
        $this->actingAs($a)->putJson("/api/shorts/{$short->uuid}/favorite", [], ['X-Canal' => $otherCanal->uuid])->assertNotFound();
        $this->actingAs($a)->deleteJson("/api/shorts/{$short->uuid}/favorite", [], ['X-Canal' => $otherCanal->uuid])->assertOk();
        $this->assertDatabaseCount('watchlist_items', 1);
    }

    public function test_non_short_and_draft_cannot_be_saved_and_removed_draft_stays_removed(): void
    {
        $user = User::factory()->create();
        $movie = Content::factory()->create(['type' => 'movie']);
        $short = Content::factory()->create(['type' => 'short']);
        $this->actingAs($user)->putJson("/api/shorts/{$movie->uuid}/favorite")->assertNotFound();
        $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/favorite")->assertOk();
        $short->update(['is_published' => false]);
        $this->actingAs($user)->getJson('/api/shorts/favorites')->assertOk()->assertJsonPath('data', []);
        $this->actingAs($user)->putJson("/api/shorts/{$short->uuid}/favorite")->assertNotFound();
        $this->actingAs($user)->deleteJson("/api/shorts/{$short->uuid}/favorite")->assertOk();
        $this->assertDatabaseCount('watchlist_items', 0);
    }

    public function test_existing_vod_collection_is_preserved_and_authentication_required(): void
    {
        $user = User::factory()->create();
        $movie = Content::factory()->create(['type' => 'movie']);
        WatchlistItem::create(['user_id' => $user->id, 'content_id' => $movie->uuid]);
        $this->getJson('/api/shorts/favorites')->assertUnauthorized();
        $this->putJson("/api/shorts/{$movie->uuid}/favorite")->assertUnauthorized();
        $this->deleteJson("/api/shorts/{$movie->uuid}/favorite")->assertUnauthorized();
        $this->actingAs($user)->getJson('/api/shorts/favorites')->assertOk()->assertJsonPath('data', []);
        $this->actingAs($user)->deleteJson("/api/shorts/{$movie->uuid}/favorite")->assertOk();
        $this->assertDatabaseCount('watchlist_items', 1);
    }
}
