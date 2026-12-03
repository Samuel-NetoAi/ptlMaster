<?php

namespace App\Contracts\Video;

/**
 * Resolve URLs de reprodução a partir de uma referência opaca de vídeo
 * (`video_ref`). Obrigatória para qualquer provider — mesmo um que não
 * suporte upload real (ver VideoUploadProvider, opcional) precisa saber
 * tocar o que já existe.
 */
interface VideoPlaybackProvider
{
    /**
     * URL de reprodução completa (assinada/com TTL quando o provider suportar).
     * $contentType = Content::type ('movie'|'series'|'doc'|'short'|'miniseries')
     * — o provider decide o que fazer com isso; nem todo provider usa.
     */
    public function resolvePlaybackUrl(?string $videoRef, string $contentType, string $quality = 'auto'): string;

    /**
     * URL de preview/feed — não assinada, uso em telas de listagem
     * (catálogo, feed de shorts, preview do admin).
     */
    public function resolvePreviewUrl(?string $videoRef, string $contentType): ?string;

    /** Metadados do vídeo — null se o provider não tiver essa informação (ex.: amostras). */
    public function getVideoInfo(?string $videoRef): ?VideoInfo;
}
