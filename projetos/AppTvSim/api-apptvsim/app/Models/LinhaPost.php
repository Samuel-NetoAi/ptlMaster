<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class LinhaPost extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = [
        'author_name', 'author_avatar_url', 'body', 'media_url', 'media_type',
    ];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (LinhaPost $post) {
            $post->uuid = (string) Str::uuid();
        });
    }

    public function likes(): HasMany
    {
        return $this->hasMany(LinhaPostLike::class);
    }

    public function comments(): HasMany
    {
        return $this->hasMany(LinhaComment::class);
    }
}
