<?php

namespace Tests\Feature\Api\Progress;

use App\Models\Content;
use App\Models\User;
use App\Models\WatchProgress;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CompletedProgressTest extends TestCase
{
    use RefreshDatabase;

    public function test_completed_history_is_opt_in_and_preserves_user_and_short_filters(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        foreach ([
            [$user, 'series', true],
            [$user, 'movie', false],
            [$user, 'short', true],
            [$other, 'series', true],
        ] as [$owner, $type, $completed]) {
            $content = Content::factory()->create(['type' => $type]);
            WatchProgress::create([
                'user_id' => $owner->id,
                'content_id' => $content->id,
                'position_seconds' => 600,
                'completed' => $completed,
                'last_watched_at' => now(),
            ]);
        }

        $this->actingAs($user)->getJson('/api/progress')
            ->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.progress.completed', false);

        $response = $this->actingAs($user)->getJson('/api/progress?include_completed=true')
            ->assertOk()->assertJsonCount(2, 'data');
        $this->assertEqualsCanonicalizing(
            ['series', 'movie'],
            array_column(array_column($response->json('data'), 'content'), 'type'),
        );
    }
}
