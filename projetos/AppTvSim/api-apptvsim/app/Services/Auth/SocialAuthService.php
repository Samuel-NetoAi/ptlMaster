<?php

namespace App\Services\Auth;

use App\Services\Auth\Social\JwksIdTokenVerifier;
use App\Services\Auth\Social\SocialIdentity;
use App\Services\Auth\Social\SocialTokenInvalidException;

class SocialAuthService
{
    /** @throws SocialTokenInvalidException */
    public function resolveIdentity(string $provider, string $idToken): SocialIdentity
    {
        $claims = $this->verifierFor($provider)->verify($idToken);

        // Google/Apple às vezes mandam email_verified como string "true"/
        // "false" em vez de bool JSON — normaliza os dois formatos.
        $emailVerifiedRaw = $claims['email_verified'] ?? false;
        $emailVerified = $emailVerifiedRaw === true || $emailVerifiedRaw === 'true';

        return new SocialIdentity(
            sub: (string) $claims['sub'],
            email: $claims['email'] ?? null,
            emailVerified: $emailVerified,
            name: $claims['name'] ?? null,
        );
    }

    private function verifierFor(string $provider): JwksIdTokenVerifier
    {
        return match ($provider) {
            'google' => new JwksIdTokenVerifier(
                provider: 'google',
                jwksUrl: 'https://www.googleapis.com/oauth2/v3/certs',
                issuer: 'https://accounts.google.com',
                audiences: array_filter([config('services.google.client_id')]),
            ),
            'apple' => new JwksIdTokenVerifier(
                provider: 'apple',
                jwksUrl: 'https://appleid.apple.com/auth/keys',
                issuer: 'https://appleid.apple.com',
                audiences: array_filter([config('services.apple.bundle_id')]),
            ),
            default => throw new \InvalidArgumentException("Provider social desconhecido: {$provider}."),
        };
    }
}
