<?php

namespace App\Contracts\Video;

use Carbon\CarbonImmutable;

/**
 * URL de reprodução junto com a validade efetiva dela.
 *
 * `expiresAt` é o instante até o qual a URL entregue continua válida
 * (calculado a partir da emissão do token, não do momento da requisição).
 * Null quando o provider não conhece a validade (ex.: URL de demonstração);
 * nesse caso quem chama decide o valor informado ao cliente.
 */
final readonly class PlaybackSource
{
    public function __construct(
        public string $url,
        public ?CarbonImmutable $expiresAt,
    ) {}
}
