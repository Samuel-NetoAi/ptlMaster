<?php

namespace App\Http\Controllers\Api\Admin;

use App\Contracts\Video\VideoUploadProvider;
use App\Http\Controllers\Api\Admin\Concerns\AuthorizesCanalWrites;
use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\CreateUploadSessionRequest;
use App\Models\Content;
use App\Models\Episode;
use App\Models\Scopes\PublishedScope;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminUploadController extends Controller
{
    use AuthorizesCanalWrites;

    /**
     * Cria um vídeo (no provider ativo) e retorna as credenciais para upload TUS
     * direto do browser. Valida que o target existe ANTES de criar o vídeo para
     * evitar referências órfãs no provider.
     */
    public function createSession(CreateUploadSessionRequest $request): JsonResponse
    {
        if (! app()->bound(VideoUploadProvider::class)) {
            return response()->json([
                'error' => [
                    'code' => 'VIDEO_UPLOAD_UNAVAILABLE',
                    'message' => 'Upload de vídeo não disponível — o provedor de vídeo ativo não suporta upload.',
                    'details' => null,
                ],
            ], 501);
        }

        $targetType = $request->input('target_type');
        $targetId = $request->input('target_id');
        $title = $request->input('title');

        if ($targetType && $targetId) {
            $this->resolveTarget($targetType, $targetId);
        }

        $uploader = app(VideoUploadProvider::class);
        $guid = $uploader->createVideo($title);
        $credentials = $uploader->tusCredentials($guid);

        return response()->json([
            'data' => array_merge(['guid' => $guid], $credentials),
        ], 201);
    }

    /**
     * Vincula um video_ref a um content ou episode.
     * Pode ser chamado logo após o upload TUS terminar (antes de status=4),
     * pois o vídeo fica disponível assim que a transcodificação concluir.
     */
    public function link(Request $request): JsonResponse
    {
        $request->validate([
            'video_ref' => ['required', 'string'],
            'target_type' => ['required', 'in:content,episode'],
            'target_id' => ['required', 'string', 'uuid'],
        ]);

        $videoRef = $request->input('video_ref');
        $target = $this->resolveTarget(
            $request->input('target_type'),
            $request->input('target_id')
        );

        if ($response = $this->assertCanWriteToCanal($target->getAttribute('canal_id'), $request->user())) {
            return $response;
        }

        // video_ref não tem unicidade no banco — sem isto, reorganizar um
        // vídeo pra corrigir um vínculo errado deixaria o alvo antigo com o
        // mesmo video_ref do novo (dois registros "tocando" o mesmo vídeo em
        // vez de um só). Limpa qualquer outro content/episode que hoje
        // aponte pra este video_ref antes de vincular ao novo alvo.
        Content::withoutGlobalScope(PublishedScope::class)
            ->where('video_ref', $videoRef)
            ->when($target instanceof Content, fn ($q) => $q->where('uuid', '!=', $target->uuid))
            ->update(['video_ref' => null]);

        Episode::where('video_ref', $videoRef)
            ->when($target instanceof Episode, fn ($q) => $q->where('uuid', '!=', $target->uuid))
            ->update(['video_ref' => null]);

        $target->update(['video_ref' => $videoRef]);

        return response()->json([
            'data' => ['video_ref' => $videoRef],
        ]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function resolveTarget(string $type, string $uuid): Content|Episode
    {
        if ($type === 'content') {
            return Content::withoutGlobalScope(PublishedScope::class)
                ->where('uuid', $uuid)
                ->firstOrFail();
        }

        return Episode::where('uuid', $uuid)->firstOrFail();
    }
}
