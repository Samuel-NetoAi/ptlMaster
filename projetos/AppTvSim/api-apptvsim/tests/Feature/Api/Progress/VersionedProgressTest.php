<?php

namespace Tests\Feature\Api\Progress;

use App\Models\Content;
use App\Models\User;
use App\Models\WatchProgress;
use App\Services\Auth\AccountProfiles;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class VersionedProgressTest extends TestCase
{
    use RefreshDatabase;

    private function operation(int $base, int $position = 45): array
    {
        return ['base_revision' => $base, 'operation_id' => (string) Str::uuid(),
            'position_seconds' => $position, 'duration_seconds' => 600, 'completed' => false];
    }

    public function test_response_lost_then_other_device_writes_then_old_retry_cannot_overwrite(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $a = $this->operation(0, 45);
        $this->actingAs($user)->putJson($url, $a)->assertOk()->assertJsonPath('data.progress.revision', 1);
        // A perdeu a resposta; retry imediato não muda revisão/tempo.
        $row = WatchProgress::firstOrFail();
        $watched = $row->last_watched_at->toISOString();
        $this->travel(5)->seconds();
        $this->putJson($url, $a)->assertOk()->assertJsonPath('data.progress.revision', 1);
        $this->assertSame($watched, $row->fresh()->last_watched_at->toISOString());
        $this->putJson($url, $this->operation(1, 120))->assertOk()->assertJsonPath('data.progress.revision', 2);
        $this->putJson($url, $a)->assertStatus(409)
            ->assertJsonPath('error.code', 'PROGRESS_CONFLICT')
            ->assertJsonPath('data.progress.position_seconds', 120)->assertJsonPath('data.progress.revision', 2);
    }

    public function test_same_base_only_one_write_is_accepted_and_mutated_operation_is_rejected(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $a = $this->operation(0);
        $this->actingAs($user)->putJson($url, $a)->assertOk();
        $this->putJson($url, $this->operation(0, 90))->assertStatus(409);
        $a['position_seconds'] = 99;
        $this->putJson($url, $a)->assertStatus(422)->assertJsonPath('error.code', 'PROGRESS_OPERATION_MISMATCH');
        $this->assertSame(45, WatchProgress::firstOrFail()->position_seconds);
    }

    public function test_clear_preserves_revision_and_old_request_cannot_resurrect_progress(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $old = $this->operation(0);
        $this->actingAs($user)->putJson($url, $old)->assertOk();
        $clear = ['base_revision' => 1, 'operation_id' => (string) Str::uuid()];
        $this->deleteJson($url, $clear)->assertOk()->assertJsonPath('data', true)->assertJsonPath('meta.progress.revision', 2);
        $this->deleteJson($url, $clear)->assertOk()->assertJsonPath('data', true)->assertJsonPath('meta.progress.revision', 2);
        $this->getJson('/api/progress?include_completed=1')->assertJsonCount(0, 'data');
        $this->putJson($url, $old)->assertStatus(409)->assertJsonPath('data.progress.cleared', true);
        $this->getJson($url)->assertJsonPath('data.progress.position_seconds', 0)->assertJsonPath('data.progress.revision', 2);
        $this->putJson($url, $this->operation(2, 10))->assertOk()
            ->assertJsonPath('data.progress.revision', 3)->assertJsonPath('data.progress.cleared', false);
    }

    public function test_activation_blocks_old_writes_but_keeps_reads_and_authorization(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $this->actingAs($user)->putJson($url, ['position_seconds' => 10, 'completed' => false])
            ->assertOk()->assertJsonPath('data.progress.revision', 1);
        config(['progress.require_revision' => true]);
        $this->putJson($url, ['position_seconds' => 90, 'completed' => false])
            ->assertStatus(428)->assertJsonPath('error.code', 'PROGRESS_UPDATE_REQUIRED');
        $this->deleteJson($url)->assertStatus(428);
        $this->getJson($url)->assertOk()->assertJsonPath('data.progress.position_seconds', 10);
        $this->putJson($url, $this->operation(1, 20))->assertOk();
        $other = User::factory()->create();
        $this->actingAs($other)->getJson($url)->assertOk()->assertJsonPath('data.progress.position_seconds', 0);
        $this->putJson($url, $this->operation(0, 15))->assertOk()->assertJsonPath('data.progress.revision', 1);
        $this->assertSame(2, WatchProgress::withoutGlobalScopes()->count());
    }

    public function test_invalid_pair_and_profile_from_another_account_are_rejected(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        $profile = app(AccountProfiles::class)->primary($other);
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $body = $this->operation(0);
        unset($body['operation_id']);
        $this->actingAs($user)->putJson($url, $body)->assertStatus(422);
        $this->putJson($url, $this->operation(0), ['X-Profile' => $profile->uuid])->assertNotFound();
    }

    public function test_profiles_have_independent_revisions_and_stale_clear_cannot_erase_new_write(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user);
        $a = app(AccountProfiles::class)->primary($user)->uuid;
        $b = $this->postJson('/api/user/profiles', ['name' => 'Outro'])->assertCreated()->json('data.id');
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        foreach ([$a, $b] as $profile) {
            $this->putJson($url, $this->operation(0), ['X-Profile' => $profile])
                ->assertOk()->assertJsonPath('data.progress.revision', 1);
        }
        $this->putJson($url, $this->operation(1, 80), ['X-Profile' => $a])->assertOk();
        $this->deleteJson($url, ['base_revision' => 1, 'operation_id' => (string) Str::uuid()], ['X-Profile' => $a])
            ->assertStatus(409)->assertJsonPath('data.progress.position_seconds', 80);
        $this->getJson($url, ['X-Profile' => $b])->assertOk()->assertJsonPath('data.progress.revision', 1);
    }

    public function test_unknown_revision_does_not_create_row_and_operation_is_bound_to_action(): void
    {
        $user = User::factory()->create();
        $content = Content::factory()->movie()->create();
        $url = "/api/progress/{$content->uuid}";
        $this->actingAs($user)->putJson($url, $this->operation(7))->assertStatus(409)
            ->assertJsonPath('data.progress.revision', 0);
        $this->assertSame(0, WatchProgress::count());
        $operation = $this->operation(0);
        $this->putJson($url, $operation)->assertOk();
        $this->deleteJson($url, ['base_revision' => 0, 'operation_id' => $operation['operation_id']])
            ->assertStatus(422)->assertJsonPath('error.code', 'PROGRESS_OPERATION_MISMATCH');
    }
}
