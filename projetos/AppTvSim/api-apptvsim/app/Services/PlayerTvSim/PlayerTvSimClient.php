<?php

namespace App\Services\PlayerTvSim;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\RequestException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Comunicação com a API de gerenciamento do Player TV Sim
 * (player.tvsimbrasil.com.br). Contrato: INTEGRACAO-APPS.md.
 *
 * Escopo desta versão: playback e listagem de biblioteca (organização no
 * admin). A API documenta upload multipart em `POST /api/videos`; sua
 * automação para renditions depende de autorização e implementação no
 * adapter.
 */
class PlayerTvSimClient
{
    /** Limites da emissão de token (por tentativa; o retry faz até 3). */
    public const MINT_CONNECT_TIMEOUT_SECONDS = 4;

    public const MINT_TIMEOUT_SECONDS = 8;

    public function __construct(
        private ?string $baseUrl = null,
        private ?string $apiKey = null,
        private ?bool $verifySsl = null,
    ) {
        $this->baseUrl ??= rtrim((string) config('player_tvsim.base_url'), '/');
        $this->apiKey ??= (string) config('player_tvsim.api_key');
        $this->verifySsl ??= (bool) config('player_tvsim.verify_ssl', true);
    }

    /**
     * GET /api/videos/{id} — status, progresso e metadados brutos do vídeo.
     *
     * @return array<string, mixed>
     */
    public function getVideo(string $id): array
    {
        try {
            $response = $this->client()->get("/api/videos/{$id}");
        } catch (RequestException|ConnectionException $e) {
            throw $this->wrap("Falha ao consultar o vídeo {$id} no TV Sim Player.", $e);
        }

        return $response->json() ?? [];
    }

    /**
     * GET /api/videos — lista/busca a biblioteca. Só leitura, seguro para
     * retry. Uso exclusivo do admin (organizar vídeo já existente).
     *
     * @return array{items: array<int, array<string, mixed>>, total: int}
     */
    public function listVideos(?string $query, int $limit, int $offset): array
    {
        try {
            $response = $this->client()->get('/api/videos', array_filter([
                'q' => $query,
                'limit' => $limit,
                'offset' => $offset,
            ], fn ($value) => $value !== null));
        } catch (RequestException|ConnectionException $e) {
            throw $this->wrap('Falha ao listar a biblioteca do TV Sim Player.', $e);
        }

        return [
            'items' => $response->json('items') ?? [],
            'total' => (int) ($response->json('total') ?? 0),
        ];
    }

    /**
     * POST /api/videos/{id}/playback-token — gera um token de reprodução
     * assinado. Efeito colateral idempotente (só emite token novo, nunca
     * duplica o recurso) — seguro para retry automático, diferente da
     * criação de vídeo.
     *
     * @return array{id?: string, token?: string, expiresAt?: int, urls?: array<string, mixed>}
     */
    public function mintPlaybackToken(string $id, int $ttlSeconds): array
    {
        try {
            // Orçamento explícito (≈ 3 × 8 s + backoff < 30 s): a emissão roda sob
            // um lock por vídeo no provider, que precisa durar mais que ela.
            $response = $this->client()
                ->connectTimeout(self::MINT_CONNECT_TIMEOUT_SECONDS)
                ->timeout(self::MINT_TIMEOUT_SECONDS)
                ->post("/api/videos/{$id}/playback-token", ['expiresIn' => $ttlSeconds]);
        } catch (RequestException|ConnectionException $e) {
            throw $this->wrap("Falha ao gerar token de reprodução para o vídeo {$id}.", $e);
        }

        return $response->json() ?? [];
    }

    /**
     * `retry($times > 1, ..., throw: true)` (o default) já lança RequestException
     * sozinho em qualquer resposta de falha, mesmo quando o callback `$when`
     * diz "não tentar de novo" — por isso nenhum método que usa este client
     * faz `if ($response->failed())` manual, só captura no catch (mesmo
     * padrão de LegacyStreamService). Confirmado contra o servidor real
     * (401 por engano levou pro catch, não pro fluxo morto) em 2026-07-23.
     */
    private function client(int $retryTimes = 3): PendingRequest
    {
        return Http::baseUrl($this->baseUrl)
            ->withOptions(['verify' => $this->verifySsl])
            ->withHeaders([
                'X-Api-Key' => $this->apiKey,
                'Accept' => 'application/json',
            ])
            ->retry($retryTimes, 300, function (Throwable $e): bool {
                // Retenta apenas falhas transitórias: conexão/timeout e 5xx. 4xx não.
                if ($e instanceof ConnectionException) {
                    return true;
                }

                return $e instanceof RequestException && $e->response->serverError();
            });
    }

    private function wrap(string $message, Throwable $e): PlayerTvSimException
    {
        $status = $e instanceof RequestException ? $e->response->status() : null;
        Log::error($message, ['status' => $status, 'exception_type' => $e::class]);

        return new PlayerTvSimException($message, previous: $e);
    }
}
