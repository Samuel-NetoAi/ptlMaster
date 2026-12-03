<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Illuminate\Support\Str;
use Laravel\Sanctum\HasApiTokens;

// Campos de privilégio (is_admin, admin_role, is_banned, banned_*) NÃO são
// mass-assignable de propósito — são definidos por atribuição direta no servidor
// (ver AdminUserController / InvitationController) para evitar escalonamento.
#[Fillable([
    'name',
    'email',
    'password',
    'avatar_url',
    'preferred_language',
    'default_quality',
    'autoplay_enabled',
])]
#[Hidden(['password', 'remember_token'])]
class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, Notifiable;

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_admin' => 'boolean',
            'is_banned' => 'boolean',
            'banned_at' => 'datetime',
            'account_deleted_at' => 'datetime',
        ];
    }

    public function isAdmin(): bool
    {
        return (bool) $this->is_admin;
    }

    public function isSuperAdmin(): bool
    {
        return $this->admin_role === 'super_admin';
    }

    public function isEditor(): bool
    {
        return $this->admin_role === 'editor';
    }

    public function isViewer(): bool
    {
        return $this->admin_role === 'viewer';
    }

    public function hasAdminRole(string ...$roles): bool
    {
        return \in_array($this->admin_role, $roles, true);
    }

    protected static function booted(): void
    {
        static::creating(function (User $user) {
            $user->uuid = (string) Str::uuid();
        });
    }

    public function profiles(): HasMany
    {
        return $this->hasMany(AccountProfile::class);
    }

    public function watchlistItems(): HasMany
    {
        return $this->hasMany(WatchlistItem::class);
    }

    public function watchProgress(): HasMany
    {
        return $this->hasMany(WatchProgress::class);
    }

    public function shortComments(): HasMany
    {
        return $this->hasMany(ShortComment::class);
    }

    public function shortCommentLikes(): HasMany
    {
        return $this->hasMany(ShortCommentLike::class);
    }

    public function adminInvitations(): HasMany
    {
        return $this->hasMany(AdminInvitation::class, 'invited_by_id');
    }

    public function communityMemberships(): HasMany
    {
        return $this->hasMany(CommunityMember::class);
    }

    /**
     * Canais em que este admin pode escrever (pivot `admin_canal`) — só tem
     * efeito pra `editor`; `super_admin` ignora (bypass, ver
     * Canal::isWritableBy()). Ver .specs/canais-multi-tenant-painel-inicial.md,
     * §Admin restrito por canal.
     */
    public function canais(): BelongsToMany
    {
        return $this->belongsToMany(Canal::class, 'admin_canal');
    }

    public function communityPosts(): HasMany
    {
        return $this->hasMany(CommunityPost::class);
    }
}
