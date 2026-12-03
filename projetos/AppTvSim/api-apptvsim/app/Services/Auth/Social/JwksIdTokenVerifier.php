<?php

namespace App\Services\Auth\Social;

use Firebase\JWT\JWK;
use Firebase\JWT\JWT;
use Firebase\JWT\Key;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Throwable;

// Verificação genérica de id_token (JWT RS256 assinado, chave pública via
// JWKS) — o mecanismo é idêntico entre Google e Apple, só muda endpoint,
// issuer e audience esperados. Uma classe parametrizada evita duplicar
// fetch+cache+validação por provider.
class JwksIdTokenVerifier
{
    private const CACHE_TTL_SECONDS = 60 * 60 * 12;

    /** @param string[] $audiences */
    public function __construct(
        private readonly string $provider,
        private readonly string $jwksUrl,
        private readonly string $issuer,
        private readonly array $audiences,
    ) {}

    /**
     * @return array<string, mixed> claims do token, com assinatura e exp já
     *                              validados pela biblioteca JWT.
     *
     * @throws SocialTokenInvalidException
     */
    public function verify(string $idToken): array
    {
        $kid = $this->extractKid($idToken);
        $keySet = $this->resolveKeySet($kid);

        try {
            $claims = (array) JWT::decode($idToken, $keySet);
        } catch (Throwable $e) {
            throw new SocialTokenInvalidException("Token {$this->provider} inválido.", $e);
        }

        // JWT::decode só valida assinatura/exp — iss e aud são checados aqui,
        // manualmente, comparação estrita (evita token emitido pra outro app
        // do mesmo provider ser aceito).
        if (! in_array($claims['iss'] ?? null, $this->acceptedIssuers(), true)) {
            throw new SocialTokenInvalidException("Issuer inesperado para {$this->provider}.");
        }

        if (! in_array($claims['aud'] ?? null, $this->audiences, true)) {
            throw new SocialTokenInvalidException("Audience inesperado para {$this->provider}.");
        }

        if (! is_string($claims['sub'] ?? null) || $claims['sub'] === '' || strlen($claims['sub']) > 255 || ! is_numeric($claims['exp'] ?? null)) {
            throw new SocialTokenInvalidException("Identidade inválida para {$this->provider}.");
        }

        return $claims;
    }

    /** @return string[] */
    private function acceptedIssuers(): array
    {
        // Google historicamente emite o claim `iss` das duas formas.
        return $this->provider === 'google'
            ? [$this->issuer, 'accounts.google.com']
            : [$this->issuer];
    }

    private function extractKid(string $idToken): ?string
    {
        $header = explode('.', $idToken)[0] ?? '';

        try {
            $decoded = json_decode(JWT::urlsafeB64Decode($header), true, flags: JSON_THROW_ON_ERROR);
        } catch (Throwable $e) {
            throw new SocialTokenInvalidException("Token {$this->provider} malformado.", $e);
        }

        return is_array($decoded) ? ($decoded['kid'] ?? null) : null;
    }

    /** @return array<string, Key> */
    private function resolveKeySet(?string $kid): array
    {
        $cacheKey = "jwks:{$this->provider}";

        $jwks = Cache::remember($cacheKey, self::CACHE_TTL_SECONDS, fn () => $this->fetchJwks());

        if ($kid !== null && ! $this->containsKid($jwks, $kid)) {
            // kid ausente no conjunto cacheado — provável rotação de chave do
            // provider. Refaz o fetch uma única vez, sem cache, antes de
            // desistir; evita depender de deploy/flush manual pra pegar a
            // chave nova no dia em que o Google/Apple rotacionarem.
            $jwks = $this->fetchJwks();
            Cache::put($cacheKey, $jwks, self::CACHE_TTL_SECONDS);
        }

        return JWK::parseKeySet($jwks);
    }

    /** @param array<string, mixed> $jwks */
    private function containsKid(array $jwks, string $kid): bool
    {
        foreach ($jwks['keys'] ?? [] as $key) {
            if (($key['kid'] ?? null) === $kid) {
                return true;
            }
        }

        return false;
    }

    /** @return array{keys: array<int, array<string, mixed>>} */
    private function fetchJwks(): array
    {
        $response = Http::timeout(5)->get($this->jwksUrl);

        if ($response->failed()) {
            throw new SocialTokenInvalidException("Não foi possível obter as chaves públicas do {$this->provider}.");
        }

        return $response->json();
    }
}
