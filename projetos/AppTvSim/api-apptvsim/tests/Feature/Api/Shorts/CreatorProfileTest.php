<?php

namespace Tests\Feature\Api\Shorts;

use App\Models\Canal;
use App\Models\Content;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CreatorProfileTest extends TestCase
{
    use RefreshDatabase;

    public function test_profile_only_lists_published_shorts_owned_by_exact_account(): void
    {
        $owner = User::factory()->create();
        $viewer = User::factory()->create();
        $short = Content::factory()->create(['type' => 'short', 'video_ref' => 'test']);
        $short->creator_user_id = $owner->id;
        $short->save();
        Content::factory()->create(['type' => 'short', 'creator' => $owner->name]);
        foreach (['movie', 'short'] as $type) {
            $excluded = Content::factory()->create(['type' => $type, 'is_published' => false]);
            $excluded->creator_user_id = $owner->id;
            $excluded->save();
        }
        $url = '/api/creators/'.$owner->uuid;
        $this->actingAs($viewer)->getJson($url)->assertOk()
            ->assertJsonPath('data.shorts_count', 1)->assertJsonPath('data.is_self', false)
            ->assertJsonMissingPath('data.email')->assertJsonMissingPath('data.is_admin');
        $this->getJson($url.'/shorts')->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $short->uuid);
        $this->actingAs($owner)->getJson($url)->assertOk()->assertJsonPath('data.is_self', true);
    }

    public function test_follow_is_idempotent_and_unfollow_changes_real_count(): void
    {
        $owner = User::factory()->create();
        $viewer = User::factory()->create();
        $url = '/api/creators/'.$owner->uuid.'/follow';
        foreach ([1, 2] as $attempt) {
            $this->actingAs($viewer)->postJson($url)->assertOk()
                ->assertJsonPath('data.followers_count', 1)->assertJsonPath('data.is_following', true);
        }
        $this->deleteJson($url)->assertOk()->assertJsonPath('data.followers_count', 0);
        $this->actingAs($owner)->postJson($url)->assertStatus(422);
    }

    public function test_deleted_and_banned_profiles_are_not_available(): void
    {
        $viewer = User::factory()->create();
        foreach ([['account_deleted_at' => now()], ['is_banned' => true]] as $fields) {
            $owner = User::factory()->create($fields);
            $this->actingAs($viewer)->getJson('/api/creators/'.$owner->uuid)->assertNotFound();
            $this->getJson('/api/creators/'.$owner->uuid.'/shorts')->assertNotFound();
        }
    }

    public function test_all_shorts_are_accessible_by_pagination(): void
    {
        $owner = User::factory()->create();
        Content::factory()->count(25)->create(['type' => 'short', 'video_ref' => 'test'])
            ->each(function ($short) use ($owner) {
                $short->creator_user_id = $owner->id;
                $short->save();
            });
        $url = '/api/creators/'.$owner->uuid.'/shorts';
        $first = $this->actingAs($owner)->getJson($url)->assertOk()->assertJsonCount(24, 'data');
        $this->getJson($url.'?cursor='.urlencode($first->json('meta.next_cursor')))
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('meta.has_more', false);
    }

    public function test_creator_short_collection_does_not_leak_another_channel(): void
    {
        $owner = User::factory()->create();
        $other = Canal::factory()->create();
        foreach ([$this->defaultCanal->id, $other->id] as $canalId) {
            $short = Content::factory()->create(['type' => 'short', 'video_ref' => 'test']);
            $short->canal_id = $canalId;
            $short->creator_user_id = $owner->id;
            $short->save();
        }
        $this->actingAs($owner)->getJson('/api/creators/'.$owner->uuid)
            ->assertOk()->assertJsonPath('data.shorts_count', 1);
        $this->getJson('/api/creators/'.$owner->uuid.'/shorts')
            ->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_only_admin_can_explicitly_assign_and_remove_creator(): void
    {
        $owner = User::factory()->create();
        $admin = User::factory()->admin()->create();
        $payload = ['title' => 'Corte', 'canal' => $this->defaultCanal->uuid, 'creator_user' => $owner->uuid];
        $this->actingAs($owner)->postJson('/api/admin/shorts', $payload)->assertForbidden();
        $created = $this->actingAs($admin)->postJson('/api/admin/shorts', $payload)
            ->assertCreated()->assertJsonPath('data.creator_user', $owner->uuid);
        $id = $created->json('data.id');
        $this->assertDatabaseHas('contents', ['uuid' => $id, 'creator_user_id' => $owner->id]);
        $this->putJson('/api/admin/shorts/'.$id, ['creator_user' => null])
            ->assertOk()->assertJsonPath('data.creator_user', null);
    }
}
