<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreContentRequest;
use App\Http\Requests\Admin\UpdateContentRequest;
use App\Models\Canal;
use App\Models\Category;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Support\PublicStorageUrl;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\ValidationException;

class AdminContentController extends Controller
{
    use AuthorizesCanalWrites;

    public function index(Request $request): JsonResponse
    {
        // Shorts têm gestão própria em /admin/shorts — nunca aparecem aqui.
        // with('canal') evita N+1 — quem administra mais de um canal precisa
        // ver de relance a qual canal cada linha pertence.
        $query = Content::withoutGlobalScope(PublishedScope::class)->withTrashed()
            ->with('canal')
            ->where('type', '!=', 'short');

        // Editor só vê os canais em que é admin_canal; super_admin vê tudo
        // (viewer também cai aqui — leitura já era liberada pra qualquer
        // role, mas fica igualmente restrita aos canais do ator).
        if (! $request->user()->isSuperAdmin()) {
            $query->whereIn('canal_id', $request->user()->canais()->pluck('canais.id'));
        }

        // Filtro de canal (achado de baixa severidade da auditoria de
        // multi-tenancy, 2026-08-06 — super_admin com vários canais não
        // tinha como restringir a tabela a um só). uuid inválido/inexistente
        // vira canal_id -1: nunca casa com nada, sem precisar de um path de
        // erro dedicado pra um filtro de UI opcional.
        if ($request->filled('canal')) {
            $canalId = Canal::query()->where('uuid', $request->input('canal'))->value('id');
            $query->where('canal_id', $canalId ?? -1);
        }

        if ($request->filled('type')) {
            $query->where('type', $request->input('type'));
        }

        if ($request->filled('search')) {
            $query->searchTitle($request->input('search'));
        }

        $status = $request->input('status', 'all');
        if ($status === 'published') {
            $query->where('is_published', true)->whereNull('deleted_at');
        } elseif ($status === 'unpublished') {
            $query->where('is_published', false)->whereNull('deleted_at');
        } elseif ($status === 'trashed') {
            $query->onlyTrashed();
        }

        $perPage = min(max((int) $request->input('per_page', 20), 1), 100);
        $paginator = $query->orderByDesc('updated_at')->paginate($perPage);

        return response()->json([
            'data' => collect($paginator->items())->map(fn (Content $c) => $this->formatItem($c)),
            'meta' => [
                'total' => $paginator->total(),
                'per_page' => $paginator->perPage(),
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
            ],
        ]);
    }

    public function store(StoreContentRequest $request): JsonResponse
    {
        $payload = $request->validated();
        $categoryIds = $payload['category_ids'] ?? null;
        $canalUuid = $payload['canal'];
        unset($payload['category_ids'], $payload['canal']);

        $canal = $this->resolveCanalForWrite($canalUuid, $request->user());
        if ($canal instanceof JsonResponse) {
            return $canal;
        }

        $this->validateCategories($categoryIds, $canal->id);

        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->newModelInstance($payload);
        $content->canal_id = $canal->id;

        DB::transaction(function () use ($content, $categoryIds): void {
            $content->save();

            if ($categoryIds !== null) {
                $content->categories()->sync($categoryIds);
            }
        });

        return response()->json(['data' => $this->formatDetail($content)], 201);
    }

    public function show(Request $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid, withTrashed: true);

        if ($response = $this->assertCanReadCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $this->loadSeasonsWithTrashed($content);

        return response()->json(['data' => $this->formatDetail($content)]);
    }

    public function update(UpdateContentRequest $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $payload = $request->validated();
        $categoryIds = $payload['category_ids'] ?? null;
        unset($payload['category_ids']);
        $this->validateCategories($categoryIds, $content->canal_id);

        DB::transaction(function () use ($content, $payload, $categoryIds): void {
            $content->fill($payload)->save();

            if ($categoryIds !== null) {
                $content->categories()->sync($categoryIds);
            }
        });

        $fresh = $content->fresh();
        $this->loadSeasonsWithTrashed($fresh);

        return response()->json(['data' => $this->formatDetail($fresh)]);
    }

    public function destroy(Request $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $content->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    public function restore(Request $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid, onlyTrashed: true);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $content->restore();

        return response()->json(['data' => $this->formatDetail($content)]);
    }

    public function publish(Request $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $content->update(['is_published' => true]);

        return response()->json(['data' => ['is_published' => true]]);
    }

    public function unpublish(Request $request, string $uuid): JsonResponse
    {
        $content = $this->resolveContent($uuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $content->update(['is_published' => false]);

        return response()->json(['data' => ['is_published' => false]]);
    }

    public function uploadThumbnail(Request $request, string $uuid): JsonResponse
    {
        return $this->uploadImage($request, $uuid, 'thumbnail_url', 'thumbnail');
    }

    public function uploadBanner(Request $request, string $uuid): JsonResponse
    {
        return $this->uploadImage($request, $uuid, 'banner_url', 'banner');
    }

    public function uploadTitleArtwork(Request $request, string $uuid): JsonResponse
    {
        $request->validate([
            'image' => ['required', 'image', 'mimes:png,webp', 'max:5120'],
        ]);
        $content = $this->resolveContent($uuid);
        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        $old = $content->getRawOriginal('title_artwork_url');
        $path = $request->file('image')->store("images/content/{$uuid}/title", 'public');
        try {
            $content->update(['title_artwork_url' => $path]);
        } catch (\Throwable $error) {
            Storage::disk('public')->delete($path);
            throw $error;
        }
        // Keep the previous artwork until its replacement has been saved.
        if (PublicStorageUrl::isManagedFile($old) && str_starts_with($old, "images/content/{$uuid}/title/")) {
            Storage::disk('public')->delete($old);
        }

        return response()->json(['data' => ['title_artwork_url' => $content->title_artwork_url]]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    /**
     * Resolve um Content pelo uuid, sempre excluindo shorts — shorts têm
     * gestão própria em /admin/shorts (AdminShortsController), e permitir
     * acesso duplo via /admin/contents deixaria StoreShortRequest/
     * UpdateShortRequest e StoreContentRequest/UpdateContentRequest divergirem
     * sobre quais campos um short pode ter (ex.: category_ids, genres).
     */
    private function resolveContent(string $uuid, bool $withTrashed = false, bool $onlyTrashed = false): Content
    {
        $query = Content::withoutGlobalScope(PublishedScope::class)
            ->where('type', '!=', 'short')
            ->where('uuid', $uuid);

        if ($onlyTrashed) {
            $query->onlyTrashed();
        } elseif ($withTrashed) {
            $query->withTrashed();
        }

        return $query->firstOrFail();
    }

    /**
     * Carrega temporadas/episódios incluindo os excluídos (soft delete) — o
     * admin de temporadas expõe excluir/restaurar, então precisa ver o que
     * apagou pra poder desfazer, em vez de o registro só sumir da tela sem
     * rastro (mesmo raciocínio do filtro status=trashed em /admin/contents
     * e /admin/shorts).
     */
    private function loadSeasonsWithTrashed(Content $content): void
    {
        $content->load([
            'seasons' => fn ($query) => $query->withTrashed(),
            'seasons.episodes' => fn ($query) => $query->withTrashed(),
        ]);
    }

    private function uploadImage(Request $request, string $uuid, string $field, string $prefix): JsonResponse
    {
        $request->validate([
            'image' => ['required', 'image', 'mimes:jpeg,jpg,png,webp', 'max:5120'],
        ]);

        $content = $this->resolveContent($uuid);

        if ($response = $this->assertCanWriteToCanal($content->canal_id, $request->user())) {
            return $response;
        }

        // Remove imagem anterior se for arquivo nosso (não preset "asset:" nem URL externa)
        $old = $content->getRawOriginal($field);
        if (PublicStorageUrl::isManagedFile($old)) {
            Storage::disk('public')->delete($old);
        }

        $path = $request->file('image')->store("images/content/{$uuid}", 'public');

        $content->update([$field => $path]);

        return response()->json(['data' => [$field => $content->$field]]);
    }

    private function formatItem(Content $content): array
    {
        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'type' => $content->type,
            'thumbnail_url' => $content->thumbnail_url,
            'release_year' => $content->release_year,
            'is_premium' => $content->is_premium,
            'is_published' => $content->is_published,
            'video_ref' => $content->video_ref,
            'canal' => $content->canal ? ['id' => $content->canal->uuid, 'name' => $content->canal->name] : null,
            'deleted_at' => $content->deleted_at?->toIso8601String(),
            'updated_at' => $content->updated_at?->toIso8601String(),
        ];
    }

    private function validateCategories(?array $ids, int $canalId): void
    {
        if ($ids !== null && Category::where('canal_id', $canalId)->whereIn('id', $ids)->count() !== count(array_unique($ids))) {
            throw ValidationException::withMessages(['category_ids' => 'Selecione categorias do mesmo canal do título.']);
        }
    }

    private function formatDetail(Content $content): array
    {
        return [
            'id' => $content->uuid,
            'title' => $content->title,
            'type' => $content->type,
            'synopsis' => $content->synopsis ?? '',
            'thumbnail_url' => $content->thumbnail_url,
            'banner_url' => $content->banner_url,
            'title_artwork_url' => $content->title_artwork_url,
            'release_year' => $content->release_year,
            'duration_minutes' => $content->duration_minutes,
            'rating' => $content->rating,
            'is_premium' => $content->is_premium,
            'is_published' => $content->is_published,
            'video_ref' => $content->video_ref,
            'genres' => $content->genres ?? [],
            'category_ids' => $content->categories->pluck('id')->all(),
            'canal' => $content->canal ? ['id' => $content->canal->uuid, 'name' => $content->canal->name] : null,
            'cast' => $content->cast ?? [],
            'director' => $content->director,
            'participants' => $content->participants ?? [],
            'producers' => $content->producers ?? [],
            'rating_descriptors' => $content->rating_descriptors ?? [],
            'production_company' => $content->production_company,
            'rating_reason' => $content->rating_reason,
            'deleted_at' => $content->deleted_at?->toIso8601String(),
            'updated_at' => $content->updated_at?->toIso8601String(),
            'seasons' => $content->relationLoaded('seasons')
                ? $content->seasons->map(fn ($s) => [
                    'id' => $s->uuid,
                    'number' => $s->number,
                    'title' => $s->title,
                    'release_year' => $s->release_year,
                    'deleted_at' => $s->deleted_at?->toIso8601String(),
                    'episodes' => $s->episodes->map(fn ($e) => [
                        'id' => $e->uuid,
                        'number' => $e->number,
                        'title' => $e->title,
                        'synopsis' => $e->synopsis ?? '',
                        'duration_minutes' => $e->duration_minutes,
                        'thumbnail_url' => $e->thumbnail_url,
                        'video_ref' => $e->video_ref,
                        'deleted_at' => $e->deleted_at?->toIso8601String(),
                    ])->values(),
                ])->values()
                : [],
        ];
    }
}
