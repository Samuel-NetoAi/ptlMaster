<?php

namespace App\Models;

use App\Support\PublicStorageUrl;
use Database\Factories\CanalFactory;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Support\Str;

class Canal extends Model
{
    /** @use HasFactory<CanalFactory> */
    use HasFactory;

    protected $table = 'canais';

    protected $fillable = [
        'name',
        'slug',
        'logo_url',
        'header_logo_url',
        'color',
        'tagline',
        'visibility',
        'display_order',
        'is_active',
    ];

    // featured_in_launcher deliberadamente fora de $fillable: só
    // AdminCanalController::updateFeatured deve setar isso, depois de
    // validar que o canal já tem tema publicado — mass-assignment
    // pularia essa checagem.
    protected function casts(): array
    {
        return ['is_active' => 'boolean', 'featured_in_launcher' => 'boolean'];
    }

    protected static function booted(): void
    {
        static::creating(function (Canal $canal) {
            $canal->uuid = (string) Str::uuid();
        });
    }

    /**
     * Resolve pro host atual (APP_URL) em tempo de leitura — o banco guarda
     * só o path relativo, nunca a URL absoluta. Ver App\Support\PublicStorageUrl.
     */
    protected function logoUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    protected function headerLogoUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    public function isPublic(): bool
    {
        return $this->visibility === 'public';
    }

    public function admins(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'admin_canal');
    }

    public function themeVersions(): HasMany
    {
        return $this->hasMany(CanalThemeVersion::class);
    }

    public function publishedTheme(): HasOne
    {
        return $this->hasOne(CanalThemeVersion::class)->ofMany(
            ['version' => 'max'],
            fn ($query) => $query->where('status', 'published'),
        );
    }

    /**
     * Autorização de escrita admin por canal (item 3, auditoria #10):
     * super_admin sempre pode (bypass); editor só se for membro via
     * admin_canal. viewer nunca chega aqui — já barrado antes pelo
     * middleware `admin:super_admin,editor` nas rotas de escrita.
     */
    public function isWritableBy(User $user): bool
    {
        if ($user->isSuperAdmin()) {
            return true;
        }

        return $this->admins()->where('users.id', $user->id)->exists();
    }
}
