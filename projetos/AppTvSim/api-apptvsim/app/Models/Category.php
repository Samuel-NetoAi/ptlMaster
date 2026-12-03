<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Support\Str;

class Category extends Model
{
    use BelongsToCanal, HasFactory;

    protected $fillable = ['name', 'slug', 'display_order', 'is_active', 'home_role'];

    protected function casts(): array
    {
        return ['is_active' => 'boolean'];
    }

    protected static function booted(): void
    {
        static::creating(function (Category $category) {
            $category->uuid = (string) Str::uuid();
        });
    }

    public function contents(): BelongsToMany
    {
        // Tiebreaker por id é necessário: display_order pode repetir (novos
        // itens entram com default 0 até serem reordenados manualmente), e
        // cursorPaginate() monta o cursor a partir das colunas do ORDER BY —
        // sem um critério único, empates tornam o cursor ambíguo (itens podem
        // ser pulados ou duplicados entre páginas).
        return $this->belongsToMany(Content::class)
            ->withPivot('display_order')
            ->orderByPivot('display_order')
            ->orderBy('contents.id');
    }

    public function scopeActive(Builder $query): void
    {
        $query->where('is_active', true)->orderBy('display_order')->orderBy('id');
    }
}
