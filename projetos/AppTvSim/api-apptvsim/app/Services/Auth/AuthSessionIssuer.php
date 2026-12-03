<?php

namespace App\Services\Auth;

use App\Models\User;
use Illuminate\Http\JsonResponse;

class AuthSessionIssuer
{
    public function issue(User $user, string $device, int $status = 200): JsonResponse
    {
        $minutes = (int) config('sanctum.access_token_ttl_minutes');
        $expires = now()->addMinutes($minutes);
        $access = $user->createToken("access:{$device}", ['*'], $expires);
        $refresh = $user->createToken("refresh:{$device}", ['refresh'], now()->addDays(30));

        return response()->json(['data' => [
            'access_token' => $access->plainTextToken,
            'refresh_token' => $refresh->plainTextToken,
            'token_type' => 'Bearer',
            'expires_in' => $minutes * 60,
            'expires_at' => $expires->toIso8601String(),
            'user' => [
                'id' => $user->uuid, 'name' => $user->name, 'email' => $user->email,
                'avatar_url' => $user->avatar_url, 'subscription_status' => 'inactive',
                'is_admin' => (bool) $user->is_admin,
                'admin_role' => $user->is_admin ? $user->admin_role : null,
            ],
        ]], $status);
    }
}
