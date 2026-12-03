<?php

namespace App\Models;

use App\Models\Concerns\BelongsToAccountProfile;
use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class WatchProgress extends Model
{
    use BelongsToAccountProfile;
    use BelongsToCanal, HasFactory;

    protected $fillable = [
        'user_id',
        'content_id',
        'episode_id',
        'position_seconds',
        'duration_seconds',
        'completed',
        'last_watched_at',
    ];

    protected function casts(): array
    {
        return [
            'completed' => 'boolean',
            'duration_seconds' => 'integer',
            'last_watched_at' => 'datetime',
            'revision' => 'integer',
            'cleared_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function episode(): BelongsTo
    {
        return $this->belongsTo(Episode::class);
    }
}
