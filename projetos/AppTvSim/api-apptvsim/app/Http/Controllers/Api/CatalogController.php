<?php

namespace App\Http\Controllers\Api;

use App\Contracts\Video\VideoPlaybackProvider;
use App\Http\Controllers\Controller;
use App\Http\Requests\CatalogCategoryRequest;
use App\Models\Category;
use App\Models\Content;
use App\Services\TrendingService;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Pagination\CursorPaginator;
use Illuminate\Support\Collection;
use Illuminate\Validation\ValidationException;

class CatalogController extends Controller
{
    public function __construct(
        private readonly VideoPlaybackProvider $provider,
        private readonly TrendingService $trendingService,
    ) {}

    public function index(Request $request): JsonResponse
    {
        $type = $request->query('type');
        if (is_string($type) && $type !== '') {
            return $this->filteredIndex($request, $type);
        }

        $limit = min(max((int) $request->query('limit', 20), 1), 50);

        // Carrega os itens por categoria: um limit no eager-load de belongsToMany
        // limitaria o TOTAL de linhas (não por categoria), deixando categorias vazias.
        $categories = Category::active()->get();

        $data = $categories->map(function (Category $category) use ($limit, $request) {
            $items = $category->contents()->excludingShorts()->limit($limit)->get();
            $total = $category->contents()->excludingShorts()->count();

            return [
                'category' => $this->formatCategory($category),
                'items' => $items->map(fn ($c) => $this->formatItem($c, $request->boolean('include_previews', true))),
                'total' => $total,
                'has_more' => $total > $limit,
            ];
        });

        return response()->json([
            'data' => $data,
            'meta' => ['hidden_categories' => Category::where('is_active', false)->orderBy('display_order')->orderBy('id')
                ->get()->map(fn ($category) => $this->formatCategory($category))],
        ]);
    }

    public function trending(Request $request): JsonResponse
    {
        $limit = min(max((int) $request->query('limit', 10), 1), 10);

        // TrendingService/ContentView já são escopados pelo CanalContext
        // (BelongsToCanal + CanalScope, ver ResolveCanal) — não precisa
        // passar $canalIds aqui, só o dashboard admin (fora desse contexto)
        // faz isso explicitamente.
        $ranked = $this->trendingService->trending($limit);

        $rankedContents = $this->contentsInTrendingOrder($ranked);
        $contents = $this->diversifiedTrendingContents($rankedContents, $limit);

        return response()->json([
            'data' => $contents->map(fn (Content $content) => $this->formatItem($content, $request->boolean('include_previews', true))),
        ]);
    }

    /**
     * @param  Collection<int, array<string, mixed>>  $ranked
     * @return Collection<int, Content>
     */
    private function contentsInTrendingOrder($ranked)
    {
        $orderedUuids = $ranked->pluck('content.id');

        if ($orderedUuids->isEmpty()) {
            return collect();
        }

        $byUuid = Content::query()
            ->whereIn('uuid', $orderedUuids)
            ->whereNotNull('thumbnail_url')
            ->where('thumbnail_url', '!=', '')
            ->get()
            ->keyBy('uuid');

        return $orderedUuids->map(fn ($uuid) => $byUuid->get($uuid))->filter()->values();
    }

    /**
     * Completa o ranking com o catálogo publicado e intercala os tipos
     * disponíveis. O conteúdo continua vindo integralmente do banco: não há
     * títulos, IDs nem uma lista de tipos presa ao código.
     *
     * Dentro de cada tipo, itens com engajamento mantêm a ordem calculada pelo
     * TrendingService. As vagas restantes priorizam premium, ano e título para
     * produzir uma ordem estável enquanto o conteúdo ainda não tem views.
     *
     * @param  Collection<int, Content>  $rankedContents
     * @return Collection<int, Content>
     */
    private function diversifiedTrendingContents(Collection $rankedContents, int $limit): Collection
    {
        $candidates = $rankedContents->values();
        $rankedIds = $rankedContents->pluck('id');

        $availableTypes = Content::query()
            ->excludingShorts()
            ->whereNotNull('thumbnail_url')
            ->where('thumbnail_url', '!=', '')
            ->distinct()
            ->orderBy('type')
            ->pluck('type');

        foreach ($availableTypes as $type) {
            $fallback = Content::query()
                ->excludingShorts()
                ->where('type', $type)
                ->whereNotNull('thumbnail_url')
                ->where('thumbnail_url', '!=', '')
                ->when($rankedIds->isNotEmpty(), fn (Builder $query) => $query->whereNotIn('id', $rankedIds))
                ->orderByDesc('is_premium')
                ->orderByDesc('release_year')
                ->orderBy('title')
                ->limit($limit)
                ->get();

            $candidates = $candidates->concat($fallback);
        }

        $queues = $candidates
            ->unique('id')
            ->groupBy('type')
            ->map(fn (Collection $items) => $items->values());

        $diversified = collect();

        while ($diversified->count() < $limit) {
            $addedInRound = false;

            foreach ($queues as $queue) {
                if ($queue->isEmpty()) {
                    continue;
                }

                $diversified->push($queue->shift());
                $addedInRound = true;

                if ($diversified->count() === $limit) {
                    break 2;
                }
            }

            if (! $addedInRound) {
                break;
            }
        }

        return $diversified;
    }

    public function newReleases(Request $request): JsonResponse
    {
        $limit = min(max((int) $request->query('limit', 20), 1), 50);
        $query = Content::query()->excludingShorts();

        // `days`: só o que foi publicado nesse período, mais recente
        // primeiro (Busca → "Títulos adicionados recentemente"). Sem ele,
        // mantém a ordenação antiga por ano de lançamento.
        if ($request->filled('days')) {
            $days = min(max((int) $request->query('days'), 1), 365);
            $query->whereNotNull('published_at')
                ->where('published_at', '>=', now()->subDays($days))
                ->orderByDesc('published_at');
        } else {
            $query->orderByDesc('release_year');
        }

        $items = $query
            ->orderBy('title')
            ->limit($limit)
            ->get()
            ->map(fn (Content $content) => $this->formatItem($content, $request->boolean('include_previews', true)));

        return response()->json(['data' => $items]);
    }

    /**
     * Chips de filtro fixos do topo da Home (Todos/Séries/Filmes/Docs) — cada
     * `type_filter` mapeia direto pro `type` de Content, sem tabela por
     * trás. Não é tag/curadoria de verdade: os rótulos não podem prometer
     * critério (gênero, "em alta") que o filtro não aplica.
     */
    public function tags(): JsonResponse
    {
        return response()->json([
            'data' => [
                [
                    'id' => 'tag-all',
                    'label' => 'Início',
                    'slug' => 'all',
                    'type_filter' => null,
                    'sort_order' => 1,
                ],
                [
                    'id' => 'tag-series',
                    'label' => 'Séries e programas',
                    'slug' => 'series',
                    'type_filter' => 'series',
                    'sort_order' => 2,
                ],
                [
                    'id' => 'tag-movies',
                    'label' => 'Filmes',
                    'slug' => 'movies',
                    'type_filter' => 'movie',
                    'sort_order' => 3,
                ],
                [
                    'id' => 'tag-docs',
                    'label' => 'Documentários',
                    'slug' => 'documentaries',
                    'type_filter' => 'doc',
                    'sort_order' => 4,
                ],
            ],
        ]);
    }

    public function search(Request $request): JsonResponse
    {
        $q = trim((string) $request->query('q', ''));

        if ($q === '') {
            return response()->json(['data' => [], 'meta' => ['total' => 0]]);
        }

        $type = $request->query('type');
        $limit = min(max((int) $request->query('limit', 20), 1), 50);

        $query = Content::query()->searchTitle($q);

        if (is_string($type) && $type !== '') {
            $query->where('type', $type);
        }

        // Prefer the complete title/prefix before broader fragment matches.
        $phrase = implode(' ', Content::titleSearchWords($q));
        $escaped = Content::escapeTitleSearchLike($phrase);
        $query->orderByRaw(
            "CASE WHEN LOWER(title) = LOWER(?) THEN 0 WHEN title LIKE ? ESCAPE '!' THEN 1 WHEN title LIKE ? ESCAPE '!' THEN 2 ELSE 3 END",
            [$phrase, $escaped.'%', '%'.$escaped.'%'],
        )->orderBy('title')->orderBy('id');

        $items = $query
            ->limit($limit)
            ->get()
            ->map(fn (Content $content) => $this->formatItem($content, $request->boolean('include_previews', true)));

        return response()->json([
            'data' => $items,
            'meta' => ['total' => $items->count()],
        ]);
    }

    public function category(CatalogCategoryRequest $request, string $slug): JsonResponse
    {
        $category = Category::where('slug', $slug)->where('is_active', true)->first();

        if (! $category) {
            return response()->json([
                'error' => [
                    'code' => 'NOT_FOUND',
                    'message' => 'Categoria não encontrada.',
                    'details' => null,
                ],
            ], 404);
        }

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $type = $request->validated('type');

        $query = $category->contents()->excludingShorts()->ofType($type);

        /** @var CursorPaginator $paginator */
        $paginator = $query->cursorPaginate($perPage, ['*'], 'cursor');

        $total = $category->contents()->excludingShorts()->ofType($type)->count();

        return response()->json([
            'data' => collect($paginator->items())->map(fn ($c) => $this->formatItem($c, $request->boolean('include_previews', true))),
            'meta' => [
                'category' => $this->formatCategory($category),
                'next_cursor' => $paginator->nextCursor()?->encode(),
                'has_more' => $paginator->hasMorePages(),
                'total' => $total,
            ],
        ]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function formatCategory(Category $category): array
    {
        return [
            'id' => $category->uuid,
            'name' => $category->name,
            'slug' => $category->slug,
            'home_role' => $category->home_role ?? 'theme',
        ];
    }

    private function formatItem(Content $content, bool $includePreviews): array
    {
        // OTT requests metadata only; do not mint tokens or contact the Player.
        // Default true preserves previews for existing mobile clients.
        $previewUrl = $includePreviews
            ? $this->provider->resolvePreviewUrl($content->video_ref, $content->type)
            : null;

        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'type' => $content->type,
            'thumbnail_url' => $content->thumbnail_url,
            'banner_url' => $content->banner_url,
            'title_artwork_url' => $content->title_artwork_url,
            'release_year' => $content->release_year,
            'duration_minutes' => $content->duration_minutes,
            'rating' => $content->rating,
            'is_premium' => $content->is_premium,
            'genres' => $content->genres ?? [],
            'director' => $content->director,
            'preview_url' => $previewUrl,
            'published_at' => $content->published_at?->toIso8601String(),
        ];
    }

    private function filteredIndex(Request $request, string $type): JsonResponse
    {
        if (! in_array($type, ['movie', 'series', 'doc', 'short', 'miniseries'], true)) {
            throw ValidationException::withMessages([
                'type' => 'O tipo informado é inválido.',
            ]);
        }

        $limit = min(max((int) $request->query('limit', 20), 1), 50);
        $sort = $request->query('sort', 'popularity');

        $query = Content::query()->ofType($type);
        $this->applyFlatSort($query, $sort);

        if ($request->boolean('paginate')) {
            $paginator = $query->orderBy('contents.id')->cursorPaginate($limit);

            return response()->json([
                'data' => collect($paginator->items())->map(fn ($content) => $this->formatItem($content, $request->boolean('include_previews', true))),
                'meta' => ['has_more' => $paginator->hasMorePages(), 'next_cursor' => $paginator->nextCursor()?->encode()],
            ]);
        }

        $items = $query
            ->limit($limit)
            ->get()
            ->map(fn (Content $content) => $this->formatItem($content, $request->boolean('include_previews', true)));

        return response()->json(['data' => $items]);
    }

    private function applyFlatSort(Builder $query, mixed $sort): void
    {
        if ($sort === 'release_year') {
            $query->orderByDesc('release_year')->orderBy('title');

            return;
        }

        $query->orderByDesc('is_premium')
            ->orderByDesc('release_year')
            ->orderBy('title');
    }
}
