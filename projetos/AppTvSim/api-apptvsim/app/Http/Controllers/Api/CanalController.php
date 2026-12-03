<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Canal;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class CanalController extends Controller
{
    /**
     * Lista pública dos canais — sem auth, sem contexto de canal (item 1 do
     * roadmap; `X-Canal`/tenancy chegam no item 2). Só canais ativos,
     * públicos e "em destaque" (`featured_in_launcher`): esse último filtro
     * é a definição oficial de "aparece pro usuário final" — substitui as
     * listas hardcoded que existiam no launcher do Flutter ("canais como
     * objetos"). Um canal recém-criado, mesmo ativo/público, só entra aqui
     * depois de um super_admin ligar o destaque deliberadamente.
     */
    public function index(): JsonResponse
    {
        $canais = Canal::query()
            ->with('publishedTheme')
            ->where('is_active', true)
            ->where('visibility', 'public')
            ->where('featured_in_launcher', true)
            ->orderBy('display_order')
            ->orderBy('id')
            ->get();

        return response()->json([
            'data' => $canais->map(fn (Canal $canal) => $this->formatListItem($canal)),
        ]);
    }

    /**
     * Branding de um canal, por uuid ou slug — usado pelo cliente pra
     * revalidar logo/cor em segundo plano. `firstOrFail()` lança
     * ModelNotFoundException, já convertida em 404 NOT_FOUND pelo handler
     * global (bootstrap/app.php).
     */
    public function show(string $idOrSlug): JsonResponse
    {
        $canal = Canal::query()
            ->with('publishedTheme')
            ->where('is_active', true)
            ->where('visibility', 'public')
            ->where(fn ($query) => $query
                ->where('uuid', $idOrSlug)
                ->orWhere('slug', $idOrSlug))
            ->firstOrFail();

        return response()->json(['data' => $this->formatDetail($canal)]);
    }

    /**
     * Canais em que o admin autenticado pode escrever — usado pelo seletor
     * de canal na criação de conteúdo/short (ver
     * .specs/canais-multi-tenant-painel-inicial.md, §Admin restrito por
     * canal). Diferente de index(): aqui não filtra is_active/visibility —
     * o admin precisa gerenciar inclusive canal inativo/privado, e a
     * autorização de escrita é por admin_canal, não por essas colunas.
     */
    public function adminIndex(Request $request): JsonResponse
    {
        $user = $request->user();

        $canais = $user->isSuperAdmin()
            ? Canal::query()->with('publishedTheme')->orderBy('display_order')->orderBy('id')->get()
            : $user->canais()->with('publishedTheme')->orderBy('display_order')->orderBy('id')->get();

        return response()->json([
            'data' => $canais->map(fn (Canal $canal) => $this->formatAdminListItem($canal)),
        ]);
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private function formatAdminListItem(Canal $canal): array
    {
        return [
            ...$this->formatListItem($canal),
            'is_active' => $canal->is_active,
            'featured_in_launcher' => $canal->featured_in_launcher,
            'theme_version' => $canal->publishedTheme?->version,
        ];
    }

    private function formatListItem(Canal $canal): array
    {
        return [
            'id' => $canal->uuid,
            'slug' => $canal->slug,
            'name' => $canal->name,
            'logo_url' => $canal->logo_url,
            'header_logo_url' => $canal->header_logo_url,
            'color' => $canal->color,
            'tagline' => $canal->tagline,
            'display_order' => $canal->display_order,
            'theme' => $canal->publishedTheme?->toThemeApiArray(),
        ];
    }

    private function formatDetail(Canal $canal): array
    {
        return [
            'id' => $canal->uuid,
            'slug' => $canal->slug,
            'name' => $canal->name,
            'logo_url' => $canal->logo_url,
            'header_logo_url' => $canal->header_logo_url,
            'color' => $canal->color,
            'tagline' => $canal->tagline,
            'display_order' => $canal->display_order,
            'theme' => $canal->publishedTheme?->toThemeApiArray(),
        ];
    }
}
