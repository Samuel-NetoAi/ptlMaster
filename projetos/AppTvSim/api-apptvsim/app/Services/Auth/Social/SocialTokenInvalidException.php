<?php

namespace App\Services\Auth\Social;

use RuntimeException;
use Throwable;

// Uma exceção única para qualquer motivo de rejeição do id_token (assinatura,
// exp, iss, aud, JWKS inacessível) — o controller trata todas do mesmo jeito
// (401 genérico), então não há valor em distinguir o motivo pro cliente.
class SocialTokenInvalidException extends RuntimeException
{
    public function __construct(string $message, ?Throwable $previous = null)
    {
        parent::__construct($message, previous: $previous);
    }
}
