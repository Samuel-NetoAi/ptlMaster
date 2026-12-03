<?php

namespace Tests\Feature\Api\Profiles;

use App\Models\Content;
use App\Models\User;
use App\Models\WatchlistItem;
use App\Models\WatchProgress;
use App\Services\Auth\AccountProfiles;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ProfileConsumptionTest extends TestCase
{
    use RefreshDatabase;

    public function test_two_profiles_have_independent_favorites_progress_and_feedback(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user);
        $a = app(AccountProfiles::class)->primary($user);
        $b = $this->postJson('/api/user/profiles', ['name' => 'Outro'])->assertCreated()->json('data.id');
        $movie = Content::factory()->create(['type' => 'movie']);
        $short = Content::factory()->create(['type' => 'short']);
        foreach ([$a->uuid => 120, $b => 420] as $profile => $position) {
            $headers = ['X-Profile' => $profile];
            $this->postJson('/api/watchlist', ['content_id' => $movie->uuid], $headers)->assertOk();
            $this->putJson('/api/shorts/'.$short->uuid.'/favorite', [], $headers)->assertOk();
            $this->putJson('/api/progress/'.$movie->uuid, ['position_seconds' => $position, 'completed' => false], $headers)->assertOk();
        }
        $this->getJson('/api/progress/'.$movie->uuid, ['X-Profile' => $a->uuid])->assertOk()->assertJsonPath('data.progress.position_seconds', 120);
        $this->getJson('/api/progress/'.$movie->uuid, ['X-Profile' => $b])->assertOk()->assertJsonPath('data.progress.position_seconds', 420);
        $this->deleteJson('/api/watchlist/'.$movie->uuid, [], ['X-Profile' => $b])->assertSuccessful();
        $this->getJson('/api/watchlist', ['X-Profile' => $a->uuid])->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/watchlist', ['X-Profile' => $b])->assertOk()->assertJsonCount(0, 'data');
        $this->deleteJson('/api/shorts/'.$short->uuid.'/favorite', [], ['X-Profile' => $b])->assertOk();
        $this->getJson('/api/shorts/favorites', ['X-Profile' => $a->uuid])->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/shorts/favorites', ['X-Profile' => $b])->assertOk()->assertJsonCount(0, 'data');
        $this->putJson('/api/shorts/'.$short->uuid.'/interest', ['value' => 'not_interested', 'reason' => 'video'], ['X-Profile' => $a->uuid])->assertSuccessful();
        $this->putJson('/api/shorts/'.$short->uuid.'/interest', ['value' => 'interested'], ['X-Profile' => $b])->assertSuccessful();
        $this->assertDatabaseCount('short_feedback', 2);
        $this->assertDatabaseCount('watch_progress', 2);
    }

    public function test_legacy_records_belong_only_to_primary_and_foreign_profile_is_rejected(): void
    {
        $user = User::factory()->create();
        $movie = Content::factory()->create(['type' => 'movie']);
        WatchlistItem::create(['user_id' => $user->id, 'content_id' => $movie->uuid]);
        WatchProgress::create(['user_id' => $user->id, 'content_id' => $movie->id, 'position_seconds' => 300, 'completed' => false]);
        $this->actingAs($user);
        $b = $this->postJson('/api/user/profiles', ['name' => 'Novo'])->json('data.id');
        $this->getJson('/api/watchlist')->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/watchlist', ['X-Profile' => $b])->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/progress/'.$movie->uuid, ['X-Profile' => $b])->assertOk()->assertJsonPath('data.progress.position_seconds', 0);
        $this->actingAs(User::factory()->create())->getJson('/api/watchlist', ['X-Profile' => $b])->assertNotFound();
        $this->getJson('/api/watchlist', ['X-Profile' => 'invalid'])->assertNotFound();
        $this->getJson('/api/watchlist')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_profile_settings_do_not_change_account_credentials_and_do_not_leak_identity(): void
    {
        $user = User::factory()->create(['name' => 'Titular', 'avatar_url' => 'https://example.com/owner.png']);
        $this->actingAs($user);
        $id = $this->postJson('/api/user/profiles', ['name' => 'Filha', 'autoplay_enabled' => false])->json('data.id');
        $this->getJson('/api/user/profile', ['X-Profile' => $id])->assertOk()->assertJsonPath('data.name', 'Filha')
            ->assertJsonPath('data.email', $user->email)->assertJsonPath('data.avatar_url', null)
            ->assertJsonPath('data.autoplay_enabled', false);
        $this->patchJson('/api/user/profiles/'.$id, ['name' => 'Novo nome'])->assertOk();
        $this->assertSame('Titular', $user->fresh()->name);
        $this->getJson('/api/user/profile')->assertOk()->assertJsonPath('data.name', 'Titular');
    }

    public function test_consumption_backfill_preserves_legacy_records_and_position(): void
    {
        $user = User::factory()->create();
        $primary = app(AccountProfiles::class)->primary($user);
        $movie = Content::factory()->create(['type' => 'movie']);
        $progress = WatchProgress::create(['user_id' => $user->id, 'content_id' => $movie->id, 'position_seconds' => 1234, 'completed' => false]);
        $favorite = WatchlistItem::create(['user_id' => $user->id, 'content_id' => $movie->uuid]);
        $migration = require database_path('migrations/2026_11_23_000001_scope_consumption_to_account_profiles.php');
        $migration->backfillExistingConsumption();
        $this->assertSame($primary->id, $progress->fresh()->profile_id);
        $this->assertSame($primary->id, $favorite->fresh()->profile_id);
        $this->assertSame(1234, $progress->fresh()->position_seconds);
        $migration->backfillExistingConsumption();
        $this->assertDatabaseCount('watch_progress', 1);
        $this->assertDatabaseCount('watchlist_items', 1);
    }

    public function test_profile_photo_upload_is_owned_and_does_not_change_account_photo(): void
    {
        Storage::fake('public');
        $user = User::factory()->create(['avatar_url' => 'https://example.com/account.jpg']);
        $this->actingAs($user);
        $profile = $this->postJson('/api/user/profiles', ['name' => 'Filha'])->json('data.id');
        $first = $this->postJson('/api/user/profiles/'.$profile.'/avatar', ['avatar' => UploadedFile::fake()->image('photo.jpg')])->assertOk()->json('data.avatar_url');
        $second = $this->postJson('/api/user/profiles/'.$profile.'/avatar', ['avatar' => UploadedFile::fake()->image('new.jpg')])->assertOk()->json('data.avatar_url');
        Storage::disk('public')->assertMissing(str_replace('/storage/', '', $first));
        Storage::disk('public')->assertExists(str_replace('/storage/', '', $second));
        $this->assertSame('https://example.com/account.jpg', $user->fresh()->avatar_url);
        $this->actingAs(User::factory()->create())->postJson('/api/user/profiles/'.$profile.'/avatar', ['avatar' => UploadedFile::fake()->image('other.jpg')])->assertNotFound();
    }
}
