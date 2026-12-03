<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use App\Models\ShortFeedback;
use App\Models\ShortReport;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Botão de segurança do Explorar: interesse e denúncia de um Short. O que o
 * usuário marca como "não tenho interesse" ou denuncia deixa de aparecer no
 * feed dele (ShortsController::feed).
 */
class ShortSafetyController extends Controller
{
    public function interest(Request $request, string $contentId): JsonResponse
    {
        $payload = $request->validate([
            'value' => ['required', 'string', 'in:'.ShortFeedback::INTERESTED.','.ShortFeedback::NOT_INTERESTED],
            'reason' => ['nullable', 'string', 'in:'.implode(',', ShortFeedback::REASONS)],
            'note' => ['nullable', 'string', 'max:280'],
        ]);
        $reason = $payload['value'] === ShortFeedback::NOT_INTERESTED
            ? ($payload['reason'] ?? 'video')
            : null;
        $note = $reason !== null ? trim((string) ($payload['note'] ?? '')) : '';

        /** @var User $user */
        $user = $request->user();
        $content = $this->resolveShort($contentId);

        ShortFeedback::query()->updateOrCreate(
            ['user_id' => $user->id, 'content_id' => $content->id],
            ['interest' => $payload['value'], 'reason' => $reason, 'note' => $note !== '' ? $note : null],
        );

        return response()->json([
            'data' => [
                'short_id' => $content->uuid,
                'interest' => $payload['value'],
                'reason' => $reason,
            ],
        ]);
    }

    public function report(Request $request, string $contentId): JsonResponse
    {
        $payload = $request->validate([
            'reason' => ['required', 'string', 'in:'.implode(',', ShortReport::REASONS)],
        ]);

        /** @var User $user */
        $user = $request->user();
        $content = $this->resolveShort($contentId);

        // createOrFirst é race-safe: denunciar de novo devolve a denúncia
        // existente em vez de estourar a unique (reporter_id+content_id).
        ShortReport::query()->createOrFirst(
            ['reporter_id' => $user->id, 'content_id' => $content->id],
            ['reason' => $payload['reason']],
        );

        return response()->json([
            'data' => ['short_id' => $content->uuid, 'reported' => true],
        ]);
    }

    /** Desfazer "Tenho / Não tenho interesse" (toque acidental). */
    public function clearInterest(Request $request, string $contentId): JsonResponse
    {
        $content = $this->resolveShort($contentId);
        ShortFeedback::query()
            ->where('user_id', $request->user()->id)
            ->where('content_id', $content->id)
            ->delete();

        return response()->json(['data' => ['short_id' => $content->uuid, 'interest' => null]]);
    }

    /**
     * Desfazer a denúncia (toque acidental). Só retira enquanto ninguém da
     * equipe revisou — depois disso a denúncia faz parte do histórico.
     */
    public function withdrawReport(Request $request, string $contentId): JsonResponse
    {
        $content = $this->resolveShort($contentId);
        $deleted = ShortReport::query()
            ->where('reporter_id', $request->user()->id)
            ->where('content_id', $content->id)
            ->where('status', 'pending')
            ->delete();

        return response()->json([
            'data' => ['short_id' => $content->uuid, 'withdrawn' => $deleted > 0],
        ]);
    }

    private function resolveShort(string $contentId): Content
    {
        return Content::query()
            ->where('uuid', $contentId)
            ->where('type', 'short')
            ->firstOrFail();
    }
}
