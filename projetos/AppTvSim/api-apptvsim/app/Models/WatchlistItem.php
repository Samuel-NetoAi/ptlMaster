<?php

namespace App\Models;

use App\Models\Concerns\BelongsToAccountProfile;
use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Str;

#[Fillable(['user_id', 'content_id'])]
class WatchlistItem extends Model
{
    use BelongsToAccountProfile;
    use BelongsToCanal;

    protected static function booted(): void
    {
        static::creating(function (WatchlistItem $item) {
            $item->uuid = (string) Str::uuid();
        });
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class, 'content_id', 'uuid');
    }
}
