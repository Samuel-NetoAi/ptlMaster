<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CreatorProfileController extends Controller
{
    private function creator(string $uuid): User
    {
        return User::query()->where('uuid', $uuid)
            ->whereNull('account_deleted_at')->where('is_banned', false)->firstOrFail();
    }

    public function show(Request $request, string $uuid): JsonResponse
    {
        $creator = $this->creator($uuid);
        $shorts = Content::query()->where('type', 'short')->where('creator_user_id', $creator->id)
            ->whereNotNull('video_ref')->where('video_ref', '!=', '');

        return response()->json(['data' => [
            'id' => $creator->uuid,
            'name' => $creator->name,
            'avatar_url' => $creator->avatar_url,
            'is_self' => $creator->id === $request->user()->id,
            'followers_count' => DB::table('creator_followers')->where('creator_id', $creator->id)
                ->whereIn('follower_id', User::query()->select('id')->whereNull('account_deleted_at')->where('is_banned', false))->count(),
            'is_following' => DB::table('creator_followers')->where('creator_id', $creator->id)
                ->where('follower_id', $request->user()->id)->exists(),
            'shorts_count' => (clone $shorts)->count(),
        ]]);
    }

    public function shorts(Request $request, string $uuid): JsonResponse
    {
        $creator = $this->creator($uuid);
        $page = Content::query()->where('type', 'short')->where('creator_user_id', $creator->id)
            ->whereNotNull('video_ref')->where('video_ref', '!=', '')
            ->orderByDesc('id')->cursorPaginate(24, ['uuid', 'id', 'title', 'thumbnail_url']);

        return response()->json([
            'data' => collect($page->items())->map(fn (Content $short) => [
                'id' => $short->uuid, 'title' => $short->title, 'thumbnail_url' => $short->thumbnail_url,
            ]),
            'meta' => ['next_cursor' => $page->nextCursor()?->encode(), 'has_more' => $page->hasMorePages()],
        ]);
    }

    public function follow(Request $request, string $uuid): JsonResponse
    {
        $creator = $this->creator($uuid);
        abort_if($creator->id === $request->user()->id, 422, 'Você não pode seguir seu próprio perfil.');
        DB::table('creator_followers')->insertOrIgnore([
            'creator_id' => $creator->id, 'follower_id' => $request->user()->id,
            'created_at' => now(), 'updated_at' => now(),
        ]);

        return $this->show($request, $uuid);
    }

    public function unfollow(Request $request, string $uuid): JsonResponse
    {
        $creator = $this->creator($uuid);
        DB::table('creator_followers')->where('creator_id', $creator->id)
            ->where('follower_id', $request->user()->id)->delete();

        return $this->show($request, $uuid);
    }
}
