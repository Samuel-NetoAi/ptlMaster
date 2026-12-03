<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class CommunityPost extends Model
{
    // content_id referencia um short repostado — a ação de repostar/desfazer
    // foi removida (endpoint POST /shorts/{id}/repost descontinuado), então
    // hoje só existem linhas históricas já repostadas; a Linha/Tendências de
    // cada comunidade continua exibindo-as normalmente via repostContent().
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = ['community_id', 'user_id', 'content_id', 'body', 'media_url', 'media_type'];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (CommunityPost $post) {
            $post->uuid = (string) Str::uuid();
        });
    }

    public function community(): BelongsTo
    {
        return $this->belongsTo(Community::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function views(): HasMany
    {
        return $this->hasMany(CommunityPostView::class);
    }

    public function repostContent(): BelongsTo
    {
        return $this->belongsTo(Content::class, 'content_id');
    }
}
