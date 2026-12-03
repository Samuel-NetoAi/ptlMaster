<?php

namespace App\Contracts\Video;

/**
 * Metadados de um vídeo já processado, normalizados entre providers.
 * `status` é uma string do provider ativo; consumidores que precisam de
 * semântica cruzada devem tratá-la por meio do adapter, não comparar respostas
 * externas diretamente contra valores fixos.
 */
final class VideoInfo
{
    public function __construct(
        public readonly ?int $width,
        public readonly ?int $height,
        public readonly ?float $durationSeconds,
        public readonly ?string $status,
    ) {}
}
