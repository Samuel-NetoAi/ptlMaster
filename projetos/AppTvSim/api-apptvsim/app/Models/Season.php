<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Season extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = ['number', 'title', 'release_year', 'display_order'];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (Season $season) {
            $season->uuid = (string) Str::uuid();
        });
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function episodes(): HasMany
    {
        return $this->hasMany(Episode::class)->orderBy('display_order');
    }
}
