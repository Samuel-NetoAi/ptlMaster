<?php

namespace App\Http\Controllers\Api\Admin;

use App\Http\Controllers\Controller;
use App\Models\Canal;
use App\Models\Content;
use App\Models\Scopes\PublishedScope;
use App\Models\ShortFeedback;
use App\Models\ShortReport;
use App\Services\Shorts\ShortKeywords;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * "Reclamações semelhantes": junta o "Não tenho interesse" e as denúncias de
 * todo mundo para a equipe ver padrões — quais Shorts mais recebem recusa,
 * por qual motivo, o que as pessoas escreveram e quais palavras se repetem
 * nos textos. Só leitura; filtra por canal explícito (admin nunca usa
 * CanalContext) e respeita os canais do admin que não é super_admin.
 */
class AdminShortFeedbackController extends Controller
{
    public function __construct(private readonly ShortKeywords $keywords) {}

    public function summary(Request $request): JsonResponse
    {
        $days = min(max((int) $request->query('days', 30), 1), 365);
        $since = now()->subDays($days);

        $feedback = $this->scoped(ShortFeedback::query(), $request)
            ->where('interest', ShortFeedback::NOT_INTERESTED)
            ->where('updated_at', '>=', $since)
            ->get(['content_id', 'reason', 'note', 'updated_at']);
        $reports = $this->scoped(ShortReport::query(), $request)
            ->where('created_at', '>=', $since)
            ->get(['content_id', 'reason', 'status']);

        $contents = Content::withoutGlobalScope(PublishedScope::class)
            ->withTrashed()
            ->with('relatedContent')
            ->whereIn('id', $feedback->pluck('content_id')->merge($reports->pluck('content_id'))->unique())
            ->get()
            ->keyBy('id');

        $shorts = $feedback->groupBy('content_id')->keys()
            ->merge($reports->groupBy('content_id')->keys())
            ->unique()
            ->map(function ($contentId) use ($feedback, $reports, $contents) {
                $mine = $feedback->where('content_id', $contentId);
                $reported = $reports->where('content_id', $contentId);
                $content = $contents->get($contentId);

                return [
                    'id' => $content?->uuid,
                    'title' => $content?->title,
                    'program' => $content?->relatedContent?->title,
                    'not_interested' => [
                        'total' => $mine->count(),
                        'content' => $mine->where('reason', 'topic')->count(),
                        'program' => $mine->where('reason', 'program')->count(),
                        'unspecified' => $mine->where('reason', 'video')->count(),
                    ],
                    'reports' => [
                        'total' => $reported->count(),
                        'pending' => $reported->where('status', 'pending')->count(),
                        'by_reason' => $reported->countBy('reason'),
                    ],
                    'notes' => $mine->whereNotNull('note')
                        ->sortByDesc('updated_at')
                        ->pluck('note')
                        ->take(5)
                        ->values(),
                ];
            })
            ->sortByDesc(fn (array $row) => $row['reports']['total'] * 3 + $row['not_interested']['total'])
            ->take(20)
            ->values();

        // Palavras que mais se repetem no que as pessoas escreveram — a
        // mesma reclamação dita de jeitos diferentes aparece junta aqui.
        $keywords = $feedback->pluck('note')->filter()
            ->flatMap(fn (string $note) => $this->keywords->fromText($note))
            ->countBy()
            ->sortDesc()
            ->take(20)
            ->map(fn (int $count, string $word) => ['word' => $word, 'count' => $count])
            ->values();

        return response()->json([
            'data' => [
                'days' => $days,
                'shorts' => $shorts,
                'complaint_keywords' => $keywords,
            ],
        ]);
    }

    private function scoped(Builder $query, Request $request): Builder
    {
        $user = $request->user();
        if (! $user->isSuperAdmin()) {
            $query->whereIn('canal_id', $user->canais()->pluck('canais.id'));
        }
        if ($request->filled('canal')) {
            $canalId = Canal::query()->where('uuid', $request->input('canal'))->value('id');
            $query->where('canal_id', $canalId ?? -1);
        }

        return $query;
    }
}
