<?php

namespace App\Models\Concerns;

use App\Models\ShortReport;
use App\Support\AccountProfileContext;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;

trait BelongsToAccountProfile
{
    public static function bootBelongsToAccountProfile(): void
    {
        static::addGlobalScope('account_profile', function (Builder $query) {
            $profile = app(AccountProfileContext::class)->profile;
            if (! $profile) {
                return;
            }
            $column = $query->getModel()->qualifyColumn('profile_id');
            $owner = $query->getModel()->qualifyColumn($query->getModel() instanceof ShortReport ? 'reporter_id' : 'user_id');
            $query->where($owner, $profile->user_id)->where(function ($q) use ($profile, $column) {
                $q->where($column, $profile->id);
                // Compatibility with fixtures/old server-side producers. Only
                // the primary may see legacy rows lacking a profile.
                if ($profile->primary_slot === 1) {
                    $q->orWhereNull($column);
                }
            });
        });
        static::creating(function (Model $model) {
            $profile = app(AccountProfileContext::class)->profile;
            if ($profile) {
                $model->profile_id = $profile->id;
            }
        });
    }
}
