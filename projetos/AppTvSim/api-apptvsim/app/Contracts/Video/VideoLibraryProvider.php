<?php

namespace App\Contracts\Video;

/**
 * Lista/busca a biblioteca do provider ativo — uso exclusivo do admin (nunca
 * exposto a cliente/Flutter), para organizar vídeo já existente no provider
 * em Content/Episode/Short. Opcional, como VideoUploadProvider e
 * VideoSourceProvider — nem todo provider precisa suportar.
 */
interface VideoLibraryProvider
{
    /**
     * @return array{items: VideoLibraryItem[], total: int}
     */
    public function listVideos(?string $query, int $limit, int $offset): array;
}
