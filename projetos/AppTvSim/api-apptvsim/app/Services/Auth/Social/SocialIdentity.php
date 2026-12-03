<?php

namespace App\Services\Auth\Social;

// Só carrega o que foi extraído de um id_token já verificado
// criptograficamente (assinatura + iss + aud + exp) — nunca dados soltos
// vindos da request. `name` é sempre tratado como dica de UX pelo chamador,
// nunca como fonte de verdade (a Apple, em especial, não garante nome no JWT).
final class SocialIdentity
{
    public function __construct(
        public readonly string $sub,
        public readonly ?string $email,
        public readonly bool $emailVerified,
        public readonly ?string $name,
    ) {}
}
