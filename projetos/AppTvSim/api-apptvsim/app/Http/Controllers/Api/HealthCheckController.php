<?php

namespace App\Http\Controllers\Api;

use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Throwable;

/**
 * Readiness check: verifica dependências reais (banco e cache) e responde 503
 * quando alguma está degradada, para que load balancer / uptime monitor reaja.
 *
 * O liveness simples continua sendo o endpoint nativo do Laravel em GET /up.
 */
class HealthCheckController
{
    public function __invoke(): JsonResponse
    {
        $checks = [
            'database' => $this->checkDatabase(),
            'cache' => $this->checkCache(),
        ];

        $healthy = ! in_array('error', $checks, true);

        return response()->json([
            'name' => 'AppTvSim API',
            'status' => $healthy ? 'ok' : 'degraded',
            'checks' => $checks,
            'version' => config('app.version', env('SENTRY_RELEASE')),
        ], $healthy ? 200 : 503);
    }

    private function checkDatabase(): string
    {
        try {
            DB::connection()->getPdo();

            return 'ok';
        } catch (Throwable $e) {
            report($e);

            return 'error';
        }
    }

    private function checkCache(): string
    {
        try {
            $key = 'health:ping';
            Cache::put($key, '1', 5);
            $ok = Cache::get($key) === '1';

            return $ok ? 'ok' : 'error';
        } catch (Throwable $e) {
            report($e);

            return 'error';
        }
    }
}
