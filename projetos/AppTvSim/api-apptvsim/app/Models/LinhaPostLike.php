<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class LinhaPostLike extends Model
{
    use BelongsToCanal, HasFactory;

    public $timestamps = false;

    protected $fillable = ['linha_post_id', 'user_id', 'created_at'];

    public function post(): BelongsTo
    {
        return $this->belongsTo(LinhaPost::class, 'linha_post_id');
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
