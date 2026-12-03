<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Content;
use Illuminate\Http\JsonResponse;

/**
 * Resolver de deep link — fallback pra links compartilhados sem o slug do
 * canal no path (formato antigo, ou qualquer cliente que só tenha o uuid do
 * conteúdo). Devolve a que canal o conteúdo pertence, pro app setar o
 * contexto certo antes de abrir. Ver
 * .specs/canais-multi-tenant-painel-inicial.md, §Deep link — resolução de
 * canal.
 */
class ResolveController extends Controller
{
    public function content(string $uuid): JsonResponse
    {
        // PublishedScope (em Content::query()) já garante que só conteúdo
        // publicado resolve — nada de rascunho vazando por aqui. CanalScope
        // não está ativo (rota pública, sem resolve.canal) de propósito: o
        // objetivo é justamente descobrir a QUAL canal o conteúdo pertence.
        $content = Content::query()
            ->where('uuid', $uuid)
            ->whereHas('canal', fn ($query) => $query
                ->where('is_active', true)
                ->where('visibility', 'public'))
            ->with('canal')
            ->first();

        // 404 genérico — não distingue "não existe" de "existe mas o canal é
        // privado", pra não vazar a existência de conteúdo de canal privado
        // (auditoria #13; mesmo princípio já aplicado nas Comunidades).
        if ($content === null) {
            return response()->json([
                'error' => ['code' => 'NOT_FOUND', 'message' => 'Conteúdo não encontrado.', 'details' => null],
            ], 404);
        }

        return response()->json([
            'data' => [
                'type' => $content->type,
                'canal' => [
                    'id' => $content->canal->uuid,
                    'slug' => $content->canal->slug,
                    'name' => $content->canal->name,
                    'logo_url' => $content->canal->logo_url,
                ],
            ],
        ]);
    }
}
