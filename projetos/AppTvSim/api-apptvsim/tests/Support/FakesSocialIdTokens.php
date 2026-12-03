<?php

namespace Tests\Support;

use Firebase\JWT\JWT;
use Illuminate\Support\Facades\Http;

// Chaves RSA efêmeras geradas somente durante os testes.
trait FakesSocialIdTokens
{
    /** @var array{private: string, n: string, e: string}|null */
    private static ?array $ephemeralKey = null;

    /** @return array{private: string, n: string, e: string} */
    private function ephemeralKey(): array
    {
        if (self::$ephemeralKey !== null) {
            return self::$ephemeralKey;
        }
        $key = openssl_pkey_new([
            'config' => __DIR__.'/openssl-test.cnf',
            'private_key_bits' => 2048,
            'private_key_type' => OPENSSL_KEYTYPE_RSA,
        ]);
        if ($key === false || ! openssl_pkey_export($key, $private, null, ['config' => __DIR__.'/openssl-test.cnf'])) {
            throw new \RuntimeException('Não foi possível gerar a chave efêmera de teste.');
        }
        $details = openssl_pkey_get_details($key);
        $encode = static fn (string $value): string => rtrim(strtr(base64_encode($value), '+/', '-_'), '=');

        return self::$ephemeralKey = [
            'private' => $private,
            'n' => $encode($details['rsa']['n']),
            'e' => $encode($details['rsa']['e']),
        ];
    }

    private const TEST_KID = 'test-kid-1';

    /** @param array<string, mixed> $claims */
    private function signSocialIdToken(array $claims, string $kid = self::TEST_KID): string
    {
        return JWT::encode($claims, $this->ephemeralKey()['private'], 'RS256', $kid);
    }

    /** Fakeia o endpoint JWKS do provider pra devolver a chave pública do keypair de teste. */
    private function fakeProviderJwks(string $jwksUrl, string $kid = self::TEST_KID): void
    {
        Http::fake([
            $jwksUrl => Http::response([
                'keys' => [[
                    'kty' => 'RSA',
                    'use' => 'sig',
                    'alg' => 'RS256',
                    'kid' => $kid,
                    'n' => $this->ephemeralKey()['n'],
                    'e' => $this->ephemeralKey()['e'],
                ]],
            ], 200),
        ]);
    }
}
