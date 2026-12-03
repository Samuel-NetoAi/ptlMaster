<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class GoogleBrowserTransaction extends Model
{
    public $incrementing = false;

    protected $keyType = 'string';

    protected $guarded = [];

    protected $hidden = ['identity', 'challenge', 'ticket_hash', 'state_hash', 'nonce_hash', 'link_code_hash'];

    protected function casts(): array
    {
        return [
            'identity' => 'encrypted:array',
            'expires_at' => 'datetime',
            'link_code_sent_at' => 'datetime',
        ];
    }

    public function erase(string $status): void
    {
        $this->forceFill([
            'status' => $status, 'identity' => null, 'ticket_hash' => null,
            'state_hash' => null, 'nonce_hash' => null, 'link_code_hash' => null,
        ])->save();
    }
}
