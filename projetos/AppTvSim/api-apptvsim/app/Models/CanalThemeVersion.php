<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Str;

class CanalThemeVersion extends Model
{
    public const TOKEN_FIELDS = [
        'primary',
        'secondary',
        'background',
        'surface',
        'text_primary',
        'text_secondary',
        'border',
        'on_primary',
        'indicator',
    ];

    // canal_id NÃO é fillable de propósito (achado moderado da auditoria de
    // multi-tenancy, 2026-08-06) — mesmo princípio dos models BelongsToCanal
    // (mass-assignment nunca deve poder mover um registro pra outro canal).
    // Aqui nunca foi setado via payload de qualquer forma: sempre por
    // `$draft->canal()->associate($lockedCanal)` (AdminCanalThemeController),
    // que atribui a FK diretamente sem passar por fill().
    protected $fillable = [
        'version',
        'status',
        'source',
        'representative_color',
        'primary',
        'secondary',
        'background',
        'surface',
        'text_primary',
        'text_secondary',
        'border',
        'on_primary',
        'indicator',
        'layout',
        'created_by',
        'published_by',
        'published_at',
    ];

    protected function casts(): array
    {
        return [
            'layout' => 'array',
            'published_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        static::creating(function (CanalThemeVersion $theme) {
            $theme->uuid = (string) Str::uuid();
        });
    }

    public function canal(): BelongsTo
    {
        return $this->belongsTo(Canal::class);
    }

    public function creator(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by');
    }

    public function publisher(): BelongsTo
    {
        return $this->belongsTo(User::class, 'published_by');
    }

    public function toThemeApiArray(): array
    {
        return [
            'id' => $this->uuid,
            'version' => $this->version,
            'status' => $this->status,
            'source' => $this->source,
            'representative_color' => $this->representative_color,
            'tokens' => collect(self::TOKEN_FIELDS)->mapWithKeys(
                fn (string $field) => [$field => $this->{$field}],
            )->all(),
            'layout' => $this->layout,
            'published_at' => $this->published_at?->toISOString(),
            'updated_at' => $this->updated_at?->toISOString(),
        ];
    }
}
