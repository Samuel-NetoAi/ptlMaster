<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\UniqueConstraintViolationException;

class ContentView extends Model
{
    use BelongsToCanal;

    public $timestamps = false;

    protected $fillable = ['content_id', 'user_id', 'view_date', 'viewed_at'];

    protected function casts(): array
    {
        return [
            'view_date' => 'date',
            'viewed_at' => 'datetime',
        ];
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    /**
     * Registra um view, garantindo idempotência (um por usuário por conteúdo por dia).
     * Retorna true se um novo view foi registrado.
     */
    public static function record(int $contentId, int $userId): bool
    {
        $today = now()->toDateString();

        try {
            $view = static::createOrFirst(
                ['content_id' => $contentId, 'user_id' => $userId, 'view_date' => $today],
                ['viewed_at' => now()],
            );
        } catch (UniqueConstraintViolationException) {
            // View já registrada hoje — UniqueConstraintViolationException é
            // normalizada pelo Laravel independente do driver (MySQL/SQLite/
            // Postgres), diferente de checar a mensagem crua da QueryException.
            return false;
        }

        // wasRecentlyCreated é true só quando esta chamada inseriu o registro.
        return $view->wasRecentlyCreated;
    }
}
