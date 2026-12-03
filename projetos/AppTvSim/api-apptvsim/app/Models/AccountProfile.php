<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Str;

class AccountProfile extends Model
{
    protected $fillable = ['name', 'avatar_url', 'preferred_language', 'default_quality', 'autoplay_enabled'];

    protected function casts(): array
    {
        return ['autoplay_enabled' => 'boolean', 'primary_slot' => 'integer'];
    }

    protected static function booted(): void
    {
        static::creating(function (AccountProfile $profile) {
            $profile->uuid = (string) Str::uuid();
        });
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
