<?php

namespace App\Contracts\Video;

/**
 * Upload de vídeo — opcional. Um provider ativo pode não ter binding
 * nenhum desta interface (ex.: um provider só de amostras públicas), e
 * quem consome (controllers de upload do admin) deve checar
 * `app()->bound(VideoUploadProvider::class)` antes de depender dela.
 */
interface VideoUploadProvider
{
    /** Cria/registra um vídeo e retorna a referência opaca (`video_ref`). */
    public function createVideo(string $title): string;

    public function uploadVideo(string $videoRef, string $absolutePath): void;

    /** Credenciais para upload direto do browser (ex.: TUS). */
    public function tusCredentials(string $videoRef, int $ttlSeconds = 14400): array;

    /**
     * Cria e envia o vídeo numa única operação, para providers cuja API não
     * separa "registrar metadados" de "enviar bytes" (ex.: upload multipart
     * atômico). Retorna a referência opaca (`video_ref`).
     */
    public function createAndUpload(string $absolutePath, string $title): string;
}
