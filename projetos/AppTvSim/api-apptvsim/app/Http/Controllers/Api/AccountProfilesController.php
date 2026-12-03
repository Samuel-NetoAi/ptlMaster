<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AccountProfile;
use App\Services\Auth\AccountProfiles;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;

class AccountProfilesController extends Controller
{
    public function index(Request $request, AccountProfiles $profiles): JsonResponse
    {
        $profiles->primary($request->user());

        return response()->json(['data' => AccountProfile::query()
            ->where('user_id', $request->user()->id)->orderByDesc('primary_slot')->orderBy('id')
            ->get()->map(fn ($profile) => $this->format($profile))]);
    }

    public function store(Request $request, AccountProfiles $profiles): JsonResponse
    {
        $payload = $this->validatePayload($request, true);
        $profiles->primary($request->user());
        $profile = new AccountProfile($payload);
        $profile->user_id = $request->user()->id;
        $profile->save();

        return response()->json(['data' => $this->format($profile)], 201);
    }

    public function update(Request $request, string $profileId): JsonResponse
    {
        $profile = $this->owned($request, $profileId);
        $profile->update($this->validatePayload($request, false));

        return response()->json(['data' => $this->format($profile)]);
    }

    public function destroy(Request $request, string $profileId): JsonResponse
    {
        $profile = $this->owned($request, $profileId);
        if ($profile->primary_slot === 1) {
            return response()->json(['error' => [
                'code' => 'PRIMARY_PROFILE_REQUIRED',
                'message' => 'O perfil principal não pode ser removido.',
                'details' => null,
            ]], 409);
        }
        Storage::disk('public')->deleteDirectory('images/profile-avatars/'.$request->user()->uuid.'/'.$profile->uuid);
        $profile->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    public function avatar(Request $request, string $profileId): JsonResponse
    {
        $profile = $this->owned($request, $profileId);
        $request->validate(['avatar' => ['required', 'image', 'mimes:jpeg,png,webp', 'max:5120']]);
        $directory = 'images/profile-avatars/'.$request->user()->uuid.'/'.$profile->uuid;
        $oldPath = is_string($profile->avatar_url) ? parse_url($profile->avatar_url, PHP_URL_PATH) : null;
        $path = $request->file('avatar')->store($directory, 'public');
        $profile->update(['avatar_url' => Storage::disk('public')->url($path)]);
        if (is_string($oldPath) && str_starts_with($oldPath, '/storage/'.$directory.'/')) {
            Storage::disk('public')->delete(substr($oldPath, strlen('/storage/')));
        }

        return response()->json(['data' => ['avatar_url' => $profile->avatar_url]]);
    }

    private function owned(Request $request, string $id): AccountProfile
    {
        return AccountProfile::query()->where('user_id', $request->user()->id)->where('uuid', $id)->firstOrFail();
    }

    private function validatePayload(Request $request, bool $creating): array
    {
        return $request->validate([
            'name' => [$creating ? 'required' : 'sometimes', 'required', 'string', 'max:120'],
            'avatar_url' => ['sometimes', 'nullable', 'url:http,https', 'max:2048'],
            'preferred_language' => ['sometimes', Rule::in(['pt-BR', 'en-US', 'es-ES'])],
            'default_quality' => ['sometimes', Rule::in(['auto', '480p', '720p', '1080p'])],
            'autoplay_enabled' => ['sometimes', 'boolean'],
            'email' => ['prohibited'], 'password' => ['prohibited'],
            'user_id' => ['prohibited'], 'primary_slot' => ['prohibited'],
            'uuid' => ['prohibited'], 'is_primary' => ['prohibited'],
        ]);
    }

    private function format(AccountProfile $profile): array
    {
        return [
            'id' => $profile->uuid,
            'name' => $profile->name,
            'avatar_url' => $profile->avatar_url,
            'is_primary' => $profile->primary_slot === 1,
            'preferred_language' => $profile->preferred_language,
            'default_quality' => $profile->default_quality,
            'autoplay_enabled' => $profile->autoplay_enabled,
        ];
    }
}
