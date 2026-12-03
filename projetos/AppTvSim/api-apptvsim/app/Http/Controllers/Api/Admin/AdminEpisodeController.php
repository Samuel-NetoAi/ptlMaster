<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreEpisodeRequest;
use App\Http\Requests\Admin\UpdateEpisodeRequest;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Scopes\PublishedScope;
use App\Models\Season;
use App\Support\PublicStorageUrl;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class AdminEpisodeController extends Controller
{
    use AuthorizesCanalWrites;

    /**
     * Busca episódios pelo título, com série/temporada pra contexto — não é a
     * listagem normal (essa continua aninhada por temporada, index() acima).
     * Usada só pelo picker de "vincular a existente" na tela de organização
     * de vídeo (admin-apptvsim /organize) — por isso não pagina de verdade,
     * só limita, e não devolve nada quando a busca vem vazia (evita virar um
     * dump de toda a tabela pra um endpoint que só essa tela chama).
     */
    public function search(Request $request): JsonResponse
    {
        $search = trim((string) $request->input('search', ''));

        if ($search === '') {
            return response()->json(['data' => []]);
        }

        $perPage = min(max((int) $request->input('per_page', 10), 1), 50);

        $canalUuid = $request->input('canal');
        $canalId = $canalUuid !== null ? Canal::query()->where('uuid', $canalUuid)->value('id') : null;

        // withoutGlobalScope no content aninhado: séries ainda em rascunho
        // (não publicadas) precisam continuar aparecendo aqui — é o admin
        // organizando conteúdo, não o catálogo público.
        $episodes = Episode::with(['season' => function ($query) {
            $query->with(['content' => fn ($q) => $q->withoutGlobalScope(PublishedScope::class)]);
        }])
            ->when(! $request->user()->isSuperAdmin(), fn ($query) => $query
                ->whereIn('canal_id', $request->user()->canais()->pluck('canais.id')))
            // Escopo explícito por canal (opcional) — usado pelo picker de
            // episódio da grade do Ao Vivo, que só deve sugerir episódios do
            // canal selecionado, não de todos os canais que o ator administra.
            // uuid inválido/inexistente vira canal_id -1: nunca casa com
            // nada, mesmo padrão do filtro de canal em
            // AdminContentController::index.
            ->when($canalUuid !== null, fn ($query) => $query->where('canal_id', $canalId ?? -1))
            ->where('title', 'like', "%{$search}%")
            ->orderByDesc('id')
            ->limit($perPage)
            ->get();

        return response()->json([
            'data' => $episodes->map(fn (Episode $e) => [
                'id' => $e->uuid,
                'title' => $e->title,
                'video_ref' => $e->video_ref,
                'series_title' => $e->season?->content?->title,
                'season_number' => $e->season?->number,
                'number' => $e->number,
            ]),
        ]);
    }

    public function index(Request $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanReadCanal($season->canal_id, $request->user())) {
            return $response;
        }

        $episodes = $season->episodes()->withTrashed()->get()
            ->map(fn (Episode $e) => $this->formatEpisode($e));

        return response()->json(['data' => $episodes]);
    }

    public function show(Request $request, string $contentUuid, string $seasonUuid, string $episodeUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanReadCanal($season->canal_id, $request->user())) {
            return $response;
        }

        $episode = $season->episodes()->withTrashed()->where('uuid', $episodeUuid)->firstOrFail();

        return response()->json(['data' => $this->formatEpisode($episode)]);
    }

    public function store(StoreEpisodeRequest $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        $payload = $request->validated();
        $payload['display_order'] ??= ($season->episodes()->max('display_order') ?? 0) + 10;

        // make() + atribuição explícita de canal_id antes do save() — mesmo
        // raciocínio de AdminSeasonController::store (canal_id herdado do
        // pai, setado antes do creating() do BelongsToCanal rodar sem
        // contexto). season_id vem automático da relação.
        $episode = $season->episodes()->make($payload);
        $episode->canal_id = $season->canal_id;
        $episode->save();

        return response()->json(['data' => $this->formatEpisode($episode)], 201);
    }

    public function update(UpdateEpisodeRequest $request, string $contentUuid, string $seasonUuid, string $episodeUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        /** @var Episode $episode */
        $episode = $season->episodes()->where('uuid', $episodeUuid)->firstOrFail();
        $episode->fill($request->validated())->save();

        return response()->json(['data' => $this->formatEpisode($episode)]);
    }

    public function destroy(Request $request, string $contentUuid, string $seasonUuid, string $episodeUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        /** @var Episode $episode */
        $episode = $season->episodes()->where('uuid', $episodeUuid)->firstOrFail();
        $episode->delete();

        return response()->json(['data' => ['deleted' => true]]);
    }

    public function restore(Request $request, string $contentUuid, string $seasonUuid, string $episodeUuid): JsonResponse
    {
        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        /** @var Episode $episode */
        $episode = $season->episodes()->onlyTrashed()->where('uuid', $episodeUuid)->firstOrFail();
        $episode->restore();

        return response()->json(['data' => $this->formatEpisode($episode)]);
    }

    /**
     * Reordena episódios de uma temporada pelo array de UUIDs recebido.
     * Posição no array determina display_order (índice * 10).
     */
    public function reorder(Request $request, string $contentUuid, string $seasonUuid): JsonResponse
    {
        $request->validate([
            'ids' => ['required', 'array', 'min:1'],
            'ids.*' => ['required', 'string'],
        ]);

        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        $ids = $request->input('ids');
        $episodes = $season->episodes()
            ->whereIn('uuid', $ids)
            ->get()
            ->keyBy('uuid');

        if ($episodes->count() !== \count($ids)) {
            return response()->json([
                'error' => [
                    'code' => 'VALIDATION_ERROR',
                    'message' => 'Um ou mais IDs de episódio não pertencem a esta temporada.',
                    'details' => null,
                ],
            ], 422);
        }

        DB::transaction(function () use ($ids, $episodes): void {
            foreach ($ids as $position => $uuid) {
                $episodes[$uuid]->update(['display_order' => ($position + 1) * 10]);
            }
        });

        $ordered = $season->episodes()->orderBy('display_order')->get()
            ->map(fn (Episode $e) => $this->formatEpisode($e));

        return response()->json(['data' => $ordered]);
    }

    /**
     * Upload de thumbnail do episódio.
     */
    public function uploadThumbnail(Request $request, string $contentUuid, string $seasonUuid, string $episodeUuid): JsonResponse
    {
        $request->validate([
            'image' => ['required', 'image', 'mimes:jpeg,jpg,png,webp', 'max:5120'],
        ]);

        $season = $this->resolveSeason($contentUuid, $seasonUuid);

        if ($response = $this->assertCanWriteToCanal($season->canal_id, $request->user())) {
            return $response;
        }

        /** @var Episode $episode */
        $episode = $season->episodes()->where('uuid', $episodeUuid)->firstOrFail();

        $old = $episode->getRawOriginal('thumbnail_url');
        if (PublicStorageUrl::isManagedFile($old)) {
            Storage::disk('public')->delete($old);
        }

        $path = $request->file('image')->store("images/episodes/{$episodeUuid}", 'public');

        $episode->update(['thumbnail_url' => $path]);

        return response()->json(['data' => ['thumbnail_url' => $episode->thumbnail_url]]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function resolveSeason(string $contentUuid, string $seasonUuid): Season
    {
        $content = Content::withoutGlobalScope(PublishedScope::class)
            ->where('uuid', $contentUuid)
            ->firstOrFail();

        /** @var Season $season */
        $season = $content->seasons()->with('episodes')->where('uuid', $seasonUuid)->firstOrFail();

        return $season;
    }

    private function formatEpisode(Episode $episode): array
    {
        return [
            'id' => $episode->uuid,
            'number' => $episode->number,
            'title' => $episode->title,
            'synopsis' => $episode->synopsis ?? '',
            'duration_minutes' => $episode->duration_minutes,
            'thumbnail_url' => $episode->thumbnail_url,
            'video_ref' => $episode->video_ref,
            'display_order' => $episode->display_order,
            'deleted_at' => $episode->deleted_at?->toIso8601String(),
        ];
    }
}
