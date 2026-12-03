<?php

namespace Tests\Feature\Communities;

use App\Models\CommunityPost;
use App\Models\CommunityPostView;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CommunityPostTest extends TestCase
{
    use RefreshDatabase;

    public function test_cria_post_com_uuid_automatico(): void
    {
        $post = CommunityPost::factory()->create();

        $this->assertNotNull($post->uuid);
    }

    public function test_post_com_media_type_video_e_image(): void
    {
        $video = CommunityPost::factory()->withVideo()->create();
        $image = CommunityPost::factory()->withImage()->create();

        $this->assertSame('video', $video->fresh()->media_type);
        $this->assertSame('image', $image->fresh()->media_type);
    }

    public function test_community_post_view_record_idempotente(): void
    {
        $post = CommunityPost::factory()->create();
        $user = User::factory()->create();

        $first = CommunityPostView::record($post->id, $user->id);
        $second = CommunityPostView::record($post->id, $user->id);

        $this->assertTrue($first);
        $this->assertFalse($second);
        $this->assertDatabaseCount('community_post_views', 1);
    }

    public function test_community_post_view_record_dias_diferentes(): void
    {
        $post = CommunityPost::factory()->create();
        $user = User::factory()->create();

        CommunityPostView::create([
            'community_post_id' => $post->id,
            'user_id' => $user->id,
            'view_date' => now()->subDay()->toDateString(),
            'viewed_at' => now()->subDay(),
        ]);

        $recordedToday = CommunityPostView::record($post->id, $user->id);

        $this->assertTrue($recordedToday);
        $this->assertDatabaseCount('community_post_views', 2);
    }

    public function test_soft_delete_community_post(): void
    {
        $post = CommunityPost::factory()->create();

        $post->delete();

        $this->assertSoftDeleted('community_posts', ['id' => $post->id]);
        $this->assertNotNull(CommunityPost::withTrashed()->find($post->id));
    }
}
