<?php

namespace App\Contracts\Video;

/**
 * Item normalizado da biblioteca do provider — diferente de VideoInfo (que
 * trata `status` como opaco de propósito), aqui o status é normalizado em 4
 * baldes fixos porque o objetivo deste DTO é alimentar uma UI genérica de
 * organização, igual para qualquer provider.
 */
final class VideoLibraryItem
{
    public function __construct(
        public readonly string $id,
        public readonly string $title,
        public readonly string $status, // 'queued'|'processing'|'ready'|'error'
        public readonly ?float $durationSeconds,
        public readonly ?int $width,
        public readonly ?int $height,
        public readonly ?string $posterUrl,
        public readonly ?string $createdAt,
    ) {}
}
