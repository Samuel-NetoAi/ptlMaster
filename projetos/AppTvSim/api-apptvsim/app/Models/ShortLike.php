<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ShortLike extends Model
{
    use HasFactory;

    // A tabela só guarda created_at — não faz sentido atualizar um like.
    public $timestamps = false;

    protected $fillable = [
        'content_id',
        'user_id',
        'created_at',
    ];

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
