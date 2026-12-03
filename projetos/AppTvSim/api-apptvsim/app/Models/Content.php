<?php

namespace App\Models;

use App\Models\Concerns\BelongsToCanal;
use App\Models\Scopes\PublishedScope;
use App\Support\PublicStorageUrl;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Support\Str;

class Content extends Model
{
    use BelongsToCanal, HasFactory, SoftDeletes;

    protected $fillable = [
        'title', 'type', 'synopsis', 'thumbnail_url', 'banner_url', 'title_artwork_url',
        'release_year', 'duration_minutes', 'rating', 'is_premium', 'video_ref',
        'genres', 'cast', 'director', 'is_published',
        'participants', 'producers', 'production_company', 'rating_descriptors', 'rating_reason',
        'hashtags', 'creator', 'feed_order', 'related_content_id',
    ];

    protected function casts(): array
    {
        return [
            'is_premium' => 'boolean',
            'is_published' => 'boolean',
            'published_at' => 'datetime',
            'genres' => 'array',
            'cast' => 'array',
            'participants' => 'array',
            'producers' => 'array',
            'rating_descriptors' => 'array',
            'hashtags' => 'array',
        ];
    }

    public function getRouteKeyName(): string
    {
        return 'uuid';
    }

    /**
     * Resolve pro host atual (APP_URL) em tempo de leitura — o banco guarda
     * só o path relativo, nunca a URL absoluta. Ver App\Support\PublicStorageUrl.
     */
    protected function thumbnailUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    protected function titleArtworkUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    protected function bannerUrl(): Attribute
    {
        return Attribute::make(get: fn (?string $value) => PublicStorageUrl::resolve($value));
    }

    protected static function booted(): void
    {
        static::addGlobalScope(new PublishedScope);

        static::creating(function (Content $content) {
            $content->uuid = (string) Str::uuid();
        });

        // Marca a primeira publicação (criado já publicado, ou publicado
        // depois pelo painel). Despublicar e republicar mantém a data
        // original: o título não volta a ser "novo".
        static::saving(function (Content $content) {
            if ($content->is_published && $content->published_at === null) {
                $content->published_at = now();
            }
        });
    }

    public function categories(): BelongsToMany
    {
        return $this->belongsToMany(Category::class)
            ->withPivot('display_order');
    }

    public function seasons(): HasMany
    {
        return $this->hasMany(Season::class)->orderBy('display_order');
    }

    public function shortComments(): HasMany
    {
        return $this->hasMany(ShortComment::class);
    }

    public function shortLikes(): HasMany
    {
        return $this->hasMany(ShortLike::class);
    }

    public function contentViews(): HasMany
    {
        return $this->hasMany(ContentView::class);
    }

    /**
     * Conteúdo "completo" que este short é um recorte de (ex.: short de uma
     * cena de um filme -> o filme) — botão "Play" do rail do Explorar no
     * app. Opcional; a maioria dos shorts não tem.
     */
    public function relatedContent(): BelongsTo
    {
        return $this->belongsTo(Content::class, 'related_content_id');
    }

    public function creatorUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'creator_user_id');
    }

    public function scopeOfType(Builder $query, ?string $type): void
    {
        if ($type !== null) {
            $query->where('type', $type);
        }
    }

    /**
     * Shorts têm feed próprio (ver ShortsController) e não devem aparecer em
     * listagens genéricas de catálogo (Home: trending, novidades, categorias).
     */
    public function scopeExcludingShorts(Builder $query): void
    {
        $query->where('type', '!=', 'short');
    }

    /**
     * FULLTEXT preserves word-prefix matching, but cannot exclude titles containing
     * short/stop words absent from that index. The grouped fallback requires
     * every literal fragment and keeps canal/publication scopes outside the OR.
     */
    public function scopeSearchTitle(Builder $query, string $term): void
    {
        $words = static::titleSearchWords($term);
        if ($words === []) {
            $query->whereRaw('1 = 0');

            return;
        }
        $query->where(function (Builder $matches) use ($words, $term) {
            if ($matches->getConnection()->getDriverName() === 'mysql') {
                $matches->whereFullText('title', static::toFullTextBooleanQuery($term), ['mode' => 'boolean']);
                $matches->orWhere(fn (Builder $literal) => static::matchTitleFragments($literal, $words));
            } else {
                static::matchTitleFragments($matches, $words);
            }
        });
    }

    private static function matchTitleFragments(Builder $query, array $words): void
    {
        foreach ($words as $word) {
            $query->whereRaw("title LIKE ? ESCAPE '!'", ['%'.static::escapeTitleSearchLike($word).'%']);
        }
    }

    /** Natural language input, never MySQL operators or SQL wildcard syntax. */
    public static function titleSearchWords(string $term): array
    {
        preg_match_all('/[\p{L}\p{N}]+/u', mb_strtolower($term), $matches);

        return array_values(array_unique($matches[0]));
    }

    public static function escapeTitleSearchLike(string $term): string
    {
        return str_replace(['!', '%', '_'], ['!!', '!%', '!_'], $term);
    }

    public static function toFullTextBooleanQuery(string $term): ?string
    {
        $words = static::titleSearchWords($term);

        return $words === [] ? null : implode(' ', array_map(fn ($word) => "+{$word}*", $words));
    }

    /**
     * Próxima posição livre no feed de shorts (usado ao criar um short sem
     * feed_order explícito — admin e o comando `legacy-stream:import`).
     */
    public static function nextShortFeedOrder(): int
    {
        $max = static::withoutGlobalScope(PublishedScope::class)
            ->where('type', 'short')
            ->max('feed_order');

        return ($max ?? 0) + 10;
    }
}
