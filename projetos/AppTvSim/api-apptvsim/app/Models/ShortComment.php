<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

/**
 * `canal_id` denormalizado de `content_id` (mesmo padrão de Season/Episode) —
 * ver .specs/canais-multi-tenant-painel-inicial.md e o achado crítico da
 * auditoria de 2026-08-06: sem o `CanalScope`, o route-model-binding de
 * `toggleLike`/`report`/`destroy` (ShortCommentController) não filtrava por
 * canal, permitindo curtir/denunciar comentário de outro canal por IDOR.
 */
class ShortComment extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = [
        'content_id',
        'user_id',
        'parent_id',
        'body',
    ];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (ShortComment $comment) {
            $comment->uuid = (string) Str::uuid();
        });
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function author(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function parent(): BelongsTo
    {
        return $this->belongsTo(self::class, 'parent_id');
    }

    public function replies(): HasMany
    {
        return $this->hasMany(self::class, 'parent_id')->orderBy('created_at');
    }

    public function likes(): HasMany
    {
        return $this->hasMany(ShortCommentLike::class);
    }
}
