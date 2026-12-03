<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\UniqueConstraintViolationException;

class CommunityPostView extends Model
{
    use BelongsToCanal;

    public $timestamps = false;

    protected $fillable = ['community_post_id', 'user_id', 'view_date', 'viewed_at'];

    protected function casts(): array
    {
        return [
            'view_date' => 'date',
            'viewed_at' => 'datetime',
        ];
    }

    public function post(): BelongsTo
    {
        return $this->belongsTo(CommunityPost::class, 'community_post_id');
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /**
     * Registra um view, garantindo idempotência (um por usuário por post por dia).
     * Retorna true se um novo view foi registrado.
     */
    public static function record(int $postId, int $userId): bool
    {
        $today = now()->toDateString();

        try {
            $view = static::createOrFirst(
                ['community_post_id' => $postId, 'user_id' => $userId, 'view_date' => $today],
                ['viewed_at' => now()],
            );
        } catch (UniqueConstraintViolationException) {
            return false;
        }

        return $view->wasRecentlyCreated;
    }
}
