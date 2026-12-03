<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Database\Factories\HorarioFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Str;

class Horario extends Model
{
    /** @use HasFactory<HorarioFactory> */
    use BelongsToCanal, HasFactory;

    protected $fillable = [
        'type', 'day_of_week', 'start_time', 'end_time',
        'content_id', 'episode_id', 'is_active',
    ];

    protected function casts(): array
    {
        return [
            'day_of_week' => 'integer',
            'is_active' => 'boolean',
        ];
    }

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (Horario $horario) {
            $horario->uuid = (string) Str::uuid();
        });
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
