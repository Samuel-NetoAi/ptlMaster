<?php

namespace App\Http\Controllers;

use App\Models\Canal;
use App\Models\Content;
use App\Support\ChannelThemeTemplate;
use Illuminate\View\View;

class ShortsLandingController extends Controller
{
    /**
     * Página pública (sem auth) de fallback/preview pra link compartilhado de
     * short — usada por crawlers de preview (WhatsApp/Instagram/Twitter, que
     * não rodam JS) e por quem abre o link sem o app instalado. Quando o app
     * está instalado e o App Link/Universal Link verifica, o SO intercepta
     * antes dessa página ser sequer carregada.
     *
     * Só expõe metadado (título/sinopse/thumbnail) — nunca video_ref nem URL
     * de stream, que só saem do endpoint autenticado /api/shorts/{id}.
     *
     * Formato antigo (sem canal no path) — mantido pra links já
     * compartilhados continuarem funcionando. Ver showWithCanal() pro
     * formato novo.
     *
     * Route-model binding não passa pelo CanalScope (é no-op fora de
     * request com CanalContext setado, ver CanalScope), então o canal dono
     * do conteúdo é validado aqui manualmente — mesmo critério de
     * showWithCanal(): link de canal inativo ou privado é tratado como
     * inválido, não como "ignora e mostra assim mesmo".
     */
    public function show(Content $content): View
    {
        $canal = $content->canal;

        abort_unless($canal !== null && $canal->is_active && $canal->isPublic(), 404);

        return $this->render($content, $canal, url("/shorts/{$content->uuid}"));
    }

    /**
     * Formato novo do link — inclui o slug do canal dono do conteúdo (ver
     * .specs/canais-multi-tenant-painel-inicial.md, §Deep link — resolução
     * de canal). O slug no path é validado contra o canal_id real do
     * conteúdo: um slug incompatível (ou de canal inativo/privado) é tratado
     * como link inválido, não como "ignora o slug e mostra assim mesmo".
     */
    public function showWithCanal(string $canalSlug, Content $content): View
    {
        $canal = Canal::query()
            ->where('slug', $canalSlug)
            ->where('is_active', true)
            ->where('visibility', 'public')
            ->first();

        abort_unless($canal !== null && $content->canal_id === $canal->id, 404);

        return $this->render($content, $canal, url("/c/{$canalSlug}/shorts/{$content->uuid}"));
    }

    /**
     * Página compartilhada por todo canal (branding via dado, não por
     * template dedicado) — ver .specs/canais-multi-tenant-painel-inicial.md,
     * §Deep link: "link compartilhado... seta o X-Canal e a branding desse
     * canal". A cor do botão usa o contraste já calculado por
     * ChannelThemeTemplate (mesma lógica do tema publicável), não um valor
     * fixo.
     */
    private function render(Content $content, Canal $canal, string $canonicalUrl): View
    {
        abort_unless($content->type === 'short', 404);

        return view('shorts.show', [
            'title' => $content->title,
            'description' => $content->synopsis ?? '',
            'thumbnailUrl' => $content->thumbnail_url,
            'canonicalUrl' => $canonicalUrl,
            'canalName' => $canal->name,
            'canalColor' => $canal->color,
            'canalForeground' => ChannelThemeTemplate::bestForeground($canal->color),
        ]);
    }
}
