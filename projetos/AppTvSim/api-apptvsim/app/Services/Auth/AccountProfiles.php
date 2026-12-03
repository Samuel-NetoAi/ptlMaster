<?php

namespace App\Services\Auth;

use App\Models\AccountProfile;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class AccountProfiles
{
    public function primary(User $user): AccountProfile
    {
        return DB::transaction(function () use ($user) {
            // Serialize bootstrap against this account, even on concurrent devices.
            $owner = User::query()->whereKey($user->id)->lockForUpdate()->firstOrFail();
            $existing = AccountProfile::query()->where('user_id', $owner->id)->where('primary_slot', 1)->first();
            if ($existing) {
                return $existing;
            }

            $profile = new AccountProfile([
                'name' => mb_substr($owner->name ?: 'Principal', 0, 120),
                'avatar_url' => $owner->avatar_url,
                'preferred_language' => $owner->preferred_language ?: 'pt-BR',
                'default_quality' => $owner->default_quality ?: 'auto',
                'autoplay_enabled' => $owner->autoplay_enabled ?? true,
            ]);
            $profile->user_id = $owner->id;
            $profile->primary_slot = 1;
            $profile->save();

            return $profile;
        });
    }
}
