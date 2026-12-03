<?php

namespace Tests\Feature\Communities;

use App\Models\Community;
use App\Models\CommunityMember;
use App\Models\CommunityPost;
use App\Models\User;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CommunityTest extends TestCase
{
    use RefreshDatabase;

    public function test_cria_comunidade_com_uuid_automatico(): void
    {
        $community = Community::factory()->create();

        $this->assertNotNull($community->uuid);
    }

    public function test_route_key_name_e_uuid(): void
    {
        $this->assertSame('uuid', (new Community)->getRouteKeyName());
    }

    public function test_unique_constraint_impede_membership_duplicada(): void
    {
        $community = Community::factory()->create();
        $user = User::factory()->create();

        CommunityMember::create(['community_id' => $community->id, 'user_id' => $user->id]);

        $this->expectException(QueryException::class);

        CommunityMember::create(['community_id' => $community->id, 'user_id' => $user->id]);
    }

    public function test_membership_status_active_invited_requested(): void
    {
        $community = Community::factory()->create();

        foreach (['active', 'invited', 'requested'] as $status) {
            $member = CommunityMember::create([
                'community_id' => $community->id,
                'user_id' => User::factory()->create()->id,
                'status' => $status,
            ]);

            $this->assertSame($status, $member->fresh()->status);
        }
    }

    public function test_created_by_id_null_on_delete(): void
    {
        $creator = User::factory()->create();
        $community = Community::factory()->create(['created_by_id' => $creator->id]);

        $creator->delete();

        $this->assertNull($community->fresh()->created_by_id);
        $this->assertNotNull(Community::find($community->id));
    }

    public function test_invited_by_id_null_on_delete(): void
    {
        $inviter = User::factory()->create();
        $community = Community::factory()->create();
        $member = CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => User::factory()->create()->id,
            'status' => 'invited',
            'invited_by_id' => $inviter->id,
        ]);

        $inviter->delete();

        $this->assertNull($member->fresh()->invited_by_id);
        $this->assertNotNull(CommunityMember::find($member->id));
    }

    public function test_cascade_delete_membership_ao_deletar_usuario(): void
    {
        $community = Community::factory()->create();
        $user = User::factory()->create();
        $member = CommunityMember::create(['community_id' => $community->id, 'user_id' => $user->id]);

        $user->delete();

        $this->assertDatabaseMissing('community_members', ['id' => $member->id]);
    }

    public function test_cascade_delete_membership_e_posts_ao_deletar_comunidade(): void
    {
        $community = Community::factory()->create();
        $member = CommunityMember::create([
            'community_id' => $community->id,
            'user_id' => User::factory()->create()->id,
        ]);
        $post = CommunityPost::factory()->create(['community_id' => $community->id]);

        // forceDelete (não soft delete) é o que de fato dispara o cascadeOnDelete
        // do banco — um delete() comum só marca deleted_at, mantendo a FK intacta.
        $community->forceDelete();

        $this->assertDatabaseMissing('community_members', ['id' => $member->id]);
        $this->assertDatabaseMissing('community_posts', ['id' => $post->id]);
    }
}
