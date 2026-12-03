<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ShortCommentReport extends Model
{
    use HasFactory;

    protected $fillable = [
        'reporter_id',
        'comment_id',
        'content_id',
        'reason',
        'status',
    ];

    public function comment(): BelongsTo
    {
        return $this->belongsTo(ShortComment::class, 'comment_id');
    }

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_id');
    }
}
