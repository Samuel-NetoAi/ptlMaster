<?php

namespace Tests\Feature\Api;

use Illuminate\Support\Facades\Config;
use Tests\TestCase;

/**
 * CORS para clientes web (painel, futuro app de Smart TV): origens só por
 * allowlist (CORS_ALLOWED_ORIGINS), sem credenciais, e Retry-After exposto.
 * A origem real do app de TV é medida na prova de conceito antes de entrar
 * na allowlist (plano em docs/tv/PLANO-OTT-SMART-TV.md §4.2).
 */
class SmartTvCorsTest extends TestCase
{
    private function preflight(string $origin)
    {
        return $this->call('OPTIONS', '/api/playback/abc/url', server: [
            'HTTP_ORIGIN' => $origin,
            'HTTP_ACCESS_CONTROL_REQUEST_METHOD' => 'POST',
            'HTTP_ACCESS_CONTROL_REQUEST_HEADERS' => 'authorization,content-type,x-canal,x-profile',
        ]);
    }

    public function test_origem_da_allowlist_recebe_preflight_com_headers_do_app(): void
    {
        Config::set('cors.allowed_origins', ['http://tv.example.test']);

        $response = $this->preflight('http://tv.example.test');

        $this->assertSame('http://tv.example.test', $response->headers->get('Access-Control-Allow-Origin'));
        $allowedHeaders = strtolower((string) $response->headers->get('Access-Control-Allow-Headers'));
        foreach (['authorization', 'x-canal', 'x-profile'] as $header) {
            $this->assertStringContainsString($header, $allowedHeaders);
        }
        $this->assertNull($response->headers->get('Access-Control-Allow-Credentials'));
    }

    public function test_origem_fora_da_allowlist_nao_recebe_permissao(): void
    {
        Config::set('cors.allowed_origins', ['http://tv.example.test']);

        // Com uma origem só, o header traz essa origem fixa (o browser bloqueia
        // quem não bate); o que importa é nunca ecoar a origem pedida nem '*'.
        foreach (['http://malicioso.example.test', 'null'] as $origin) {
            $allowed = $this->preflight($origin)->headers->get('Access-Control-Allow-Origin');
            $this->assertNotSame($origin, $allowed);
            $this->assertNotSame('*', $allowed);
        }
    }

    public function test_retry_after_fica_exposto_para_clientes_web(): void
    {
        Config::set('cors.allowed_origins', ['http://tv.example.test']);

        $response = $this->getJson('/api/health', ['Origin' => 'http://tv.example.test']);

        $this->assertSame('http://tv.example.test', $response->headers->get('Access-Control-Allow-Origin'));
        $this->assertStringContainsString('retry-after', strtolower((string) $response->headers->get('Access-Control-Expose-Headers')));
    }
}
