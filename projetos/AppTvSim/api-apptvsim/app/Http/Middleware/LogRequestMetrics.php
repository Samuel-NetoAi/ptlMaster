<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use Sentry\Laravel\Integration;
use Symfony\Component\HttpFoundation\Response;

/**
 * Loga métricas básicas de cada requisição da API em formato estruturado (JSON),
 * viabilizando agregação de requests/s, latência e erros 5xx a partir dos logs.
 *
 * - Gera um request_id (UUID) e o expõe no header X-Request-Id da resposta.
 * - Propaga o request_id ao Sentry para correlacionar log <-> erro.
 * - O log é emitido em terminate(), após a resposta ser enviada ao cliente,
 *   para não somar latência ao tempo percebido.
 */
class LogRequestMetrics
{
    public function handle(Request $request, Closure $next): Response
    {
        // Reaproveita um request_id de entrada (ex.: proxy) ou gera um novo.
        $requestId = $request->headers->get('X-Request-Id') ?: (string) Str::uuid();
        $request->attributes->set('request_id', $requestId);
        $request->attributes->set('request_start', microtime(true));

        // Correlaciona eventuais erros capturados pelo Sentry com este request.
        Integration::configureScope(static function ($scope) use ($requestId): void {
            $scope->setTag('request_id', $requestId);
        });

        /** @var Response $response */
        $response = $next($request);

        $response->headers->set('X-Request-Id', $requestId);

        return $response;
    }

    public function terminate(Request $request, Response $response): void
    {
        $start = $request->attributes->get('request_start');
        $durationMs = $start !== null
            ? (int) round((microtime(true) - $start) * 1000)
            : null;

        Log::channel('metrics')->info('api_request', [
            'request_id' => $request->attributes->get('request_id'),
            'method' => $request->getMethod(),
            // Rota normalizada (ex.: "content/{content}") evita explosão de cardinalidade.
            'path' => $request->route()?->uri() ?? $request->path(),
            'status' => $response->getStatusCode(),
            'duration_ms' => $durationMs,
            'user_id' => $request->user()?->getAuthIdentifier(),
            'ip' => $request->ip(),
        ]);
    }
}
