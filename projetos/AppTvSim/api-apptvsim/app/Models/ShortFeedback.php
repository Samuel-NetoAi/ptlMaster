<?php

namespace App\Models;

use App\Models\Concerns\BelongsToAccountProfile;
use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** "Tenho interesse" / "Não tenho interesse" de um usuário num Short. */
class ShortFeedback extends Model
{
    use BelongsToAccountProfile;
    use BelongsToCanal;

    public const INTERESTED = 'interested';

    public const NOT_INTERESTED = 'not_interested';

    /**
     * O que a pessoa não quer: topic (o conteúdo), program (o programa) ou
     * video (fechou sem dizer — sinal fraco, só pesa com repetição).
     */
    public const REASONS = ['video', 'topic', 'program'];

    protected $table = 'short_feedback';

    protected $fillable = ['user_id', 'content_id', 'interest', 'reason', 'note'];

    public function content(): BelongsTo
    {
        return $this->belongsTo(Content::class);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
