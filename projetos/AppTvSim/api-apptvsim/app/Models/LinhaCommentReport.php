<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class LinhaCommentReport extends Model
{
    use BelongsToCanal, HasFactory;

    protected $fillable = [
        'reporter_id',
        'comment_id',
        'linha_post_id',
        'reason',
        'status',
    ];

    public function comment(): BelongsTo
    {
        return $this->belongsTo(LinhaComment::class, 'comment_id');
    }

    public function post(): BelongsTo
    {
        return $this->belongsTo(LinhaPost::class, 'linha_post_id');
    }

    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_id');
    }
}
