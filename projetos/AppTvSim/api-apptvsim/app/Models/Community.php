<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Community extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = ['name', 'description', 'visibility', 'created_by_id'];

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    protected static function booted(): void
    {
        static::creating(function (Community $community) {
            $community->uuid = (string) Str::uuid();
        });
    }

    public function members(): HasMany
    {
        return $this->hasMany(CommunityMember::class);
    }

    public function posts(): HasMany
    {
        return $this->hasMany(CommunityPost::class);
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_id');
    }

    public function isPrivate(): bool
    {
        return $this->visibility === 'private';
    }

    public function hasActiveAdmin(User $user): bool
    {
        return $this->members()
            ->where('user_id', $user->id)
            ->where('role', 'admin')
            ->where('status', 'active')
            ->exists();
    }

    public function hasActiveMember(User $user): bool
    {
        return $this->members()
            ->where('user_id', $user->id)
            ->where('status', 'active')
            ->exists();
    }

    public function scopeSearchName(Builder $query, string $term): void
    {
        if ($query->getConnection()->getDriverName() !== 'mysql') {
            $query->where('name', 'like', "%{$term}%");

            return;
        }

        $booleanQuery = static::toFullTextBooleanQuery($term);

        if ($booleanQuery === null) {
            $query->whereRaw('1 = 0');

            return;
        }

        $query->whereFullText('name', $booleanQuery, ['mode' => 'boolean']);
    }

    /**
     * Converte um termo de busca livre numa expressão boolean mode do MySQL
     * (prefixo por palavra) — null se não sobrar nada buscável.
     */
    public static function toFullTextBooleanQuery(string $term): ?string
    {
        $words = array_filter(preg_split('/\s+/', trim($term)));

        $sanitized = array_filter(array_map(
            fn ($word) => preg_replace('/[+\-<>()~*"@]+/', '', $word),
            $words
        ));

        if ($sanitized === []) {
            return null;
        }

        return implode(' ', array_map(fn ($word) => "+{$word}*", $sanitized));
    }
}
