<?php

namespace App\Contracts\Video;

/**
 * Complemento opcional de VideoPlaybackProvider: além da URL, informa a
 * validade efetiva dela e permite pedir uma URL nova (renovação forçada).
 *
 * Interface separada para não quebrar quem só implementa
 * VideoPlaybackProvider::resolvePlaybackUrl() (string), que continua igual.
 */
interface ResolvesPlaybackSource
{
    /**
     * @param  bool  $forceRefresh  Ignora a URL em cache e emite outra (ex.: o
     *                              cliente recebeu 403 de URL expirada). A URL em cache só é substituída
     *                              depois que a nova for emitida com sucesso.
     */
    public function resolvePlaybackSource(
        ?string $videoRef,
        string $contentType,
        string $quality = 'auto',
        bool $forceRefresh = false,
    ): PlaybackSource;
}
