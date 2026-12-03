<?php

namespace App\Models;

use App\Models\Concerns\BelongsToAccountProfile;
use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Denúncia de um Short (o vídeo em si, não um comentário). */
class ShortReport extends Model
{
    use BelongsToAccountProfile;
    use BelongsToCanal;

    public const REASONS = ['spam', 'offensive', 'misleading', 'inappropriate', 'other'];

    protected $fillable = ['reporter_id', 'content_id', 'reason', 'status'];

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function reporter(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reporter_id');
    }
}
