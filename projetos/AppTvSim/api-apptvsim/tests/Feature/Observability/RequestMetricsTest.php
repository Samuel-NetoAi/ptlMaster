<?php

namespace Tests\Feature\Observability;

use Illuminate\Support\Facades\Log;
use Mockery;
use Psr\Log\LoggerInterface;
use Tests\TestCase;

class RequestMetricsTest extends TestCase
{
    public function test_response_carries_request_id_header(): void
    {
        $response = $this->getJson('/api/health');

        $response->assertHeader('X-Request-Id');
    }

    public function test_logs_structured_metrics_for_each_request(): void
    {
        $metricsLogger = Mockery::spy(LoggerInterface::class);

        // Apenas o canal "metrics" é interceptado; os demais seguem reais.
        Log::partialMock()
            ->shouldReceive('channel')
            ->with('metrics')
            ->andReturn($metricsLogger);

        $this->getJson('/api/health');

        $metricsLogger->shouldHaveReceived('info')
            ->with('api_request', Mockery::on(function (array $context): bool {
                return array_key_exists('request_id', $context)
                    && array_key_exists('method', $context)
                    && array_key_exists('path', $context)
                    && array_key_exists('status', $context)
                    && array_key_exists('duration_ms', $context);
            }));
    }
}
