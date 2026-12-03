<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Horario;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ScheduleController extends Controller
{
    /**
     * Grade do Ao Vivo do canal resolvido (CanalScope, via BelongsToCanal em
     * Horario, já filtra pro canal da request — resolve.canal cuida disso
     * tanto na rota autenticada quanto na /public). Sem paginação: uma
     * semana inteira é pequena.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate(['day' => ['sometimes', 'integer', 'between:0,6']]);

        $horarios = Horario::query()
            ->where('is_active', true)
            ->when($request->filled('day'), fn ($q) => $q->where('day_of_week', (int) $request->input('day')))
            ->with(['content', 'episode.season.content'])
            ->orderBy('day_of_week')
            ->orderBy('start_time')
            ->get()
            // content()/episode.season.content já aplicam a PublishedScope de
            // Content automaticamente (relação normal, sem
            // withoutGlobalScope) — um bloco 'conteudo' apontando pra algo
            // ainda não publicado some sozinho, sem vazar título/thumbnail.
            // Episode em si não tem PublishedScope própria (só a série-mãe
            // tem), por isso checa o encadeamento até season.content, não só
            // se o episódio resolveu. Bloco 'comercial' nunca depende de
            // conteúdo, sempre passa.
            ->filter(fn (Horario $h) => $h->type === 'comercial'
                || $h->content !== null
                || $h->episode?->season?->content !== null)
            ->values();

        return response()->json(['data' => $horarios->map(fn (Horario $h) => $this->formatItem($h))->values()]);
    }

    private function formatItem(Horario $horario): array
    {
        return [
            'id' => $horario->uuid,
            'type' => $horario->type,
            'day_of_week' => $horario->day_of_week,
            'start_time' => $this->formatTime($horario->start_time),
            'end_time' => $this->formatTime($horario->end_time),
            'content' => $horario->content ? [
                'id' => $horario->content->uuid,
                'title' => $horario->content->title,
                'type' => $horario->content->type,
                'thumbnail_url' => $horario->content->thumbnail_url,
            ] : null,
            'episode' => $horario->episode ? [
                'id' => $horario->episode->uuid,
                'content_id' => $horario->episode->season?->content?->uuid,
                'title' => $horario->episode->title,
                'number' => $horario->episode->number,
                'thumbnail_url' => $horario->episode->thumbnail_url,
                'series_title' => $horario->episode->season?->content?->title,
                'season_number' => $horario->episode->season?->number,
            ] : null,
        ];
    }

    /** Mantém HH:MM para minutos exatos e preserva HH:MM:SS quando preciso. */
    private function formatTime(string $time): string
    {
        $withSeconds = substr($time, 0, 8);

        return str_ends_with($withSeconds, ':00') ? substr($withSeconds, 0, 5) : $withSeconds;
    }
}
