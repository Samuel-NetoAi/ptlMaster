<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use App\Support\PublicStorageUrl;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Episode extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = [
        'number', 'title', 'synopsis',
        'thumbnail_url', 'duration_minutes', 'video_ref', 'display_order',
    ];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    /**
     * Resolve pro host atual (APP_URL) em tempo de leitura — o banco guarda
     * só o path relativo, nunca a URL absoluta. Ver App\Support\PublicStorageUrl.
     */
    protected function thumbnailUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    protected static function booted(): void
    {
        static::creating(function (Episode $episode) {
            $episode->uuid = (string) Str::uuid();
        });
    }

    public function season(): BelongsTo
    {
        return $this->belongsTo(Season::class);
    }
}
