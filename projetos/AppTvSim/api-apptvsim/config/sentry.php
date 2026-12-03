<?php

use App\Support\GoogleBrowserTelemetry;

return [

    'before_send' => [GoogleBrowserTelemetry::class, 'event'],
    'before_send_transaction' => [GoogleBrowserTelemetry::class, 'event'],
    'before_breadcrumb' => [GoogleBrowserTelemetry::class, 'breadcrumb'],

    // O DSN do projeto no Sentry. Vazio desativa o envio (ideal em local/testing).
    'dsn' => env('SENTRY_LARAVEL_DSN', env('SENTRY_DSN')),

    // Identifica o ambiente no dashboard do Sentry (local, staging, production).
    'environment' => env('SENTRY_ENVIRONMENT', env('APP_ENV', 'production')),

    // Release: idealmente o commit/tag do deploy. Preenchido pelo CI (TV-52/53).
    'release' => env('SENTRY_RELEASE'),

    // Nunca enviar dados sensíveis do request (tokens, cookies, body) por padrão.
    'send_default_pii' => env('SENTRY_SEND_DEFAULT_PII', false),

    // Nível mínimo de breadcrumb/evento de log capturado.
    'breadcrumbs' => [
        'logs' => true,
        'cache' => true,
        'sql_queries' => true,
        'sql_bindings' => false,
        'queue_info' => true,
        'command_info' => true,
        'http_client_requests' => true,
        'notifications' => true,
    ],

    'tracing' => [
        // Amostragem de performance. Baixa em produção para conter custo/volume.
        'sql_queries' => true,
        'sql_bindings' => false,
        'queue_jobs' => true,
        'http_client_requests' => true,
        'redis_commands' => false,
        'views' => true,
        'default_integrations' => true,
        'missing_routes' => false,
    ],

    // Taxa de amostragem de performance (0.0 a 1.0).
    'traces_sample_rate' => env('SENTRY_TRACES_SAMPLE_RATE') === null
        ? null
        : (float) env('SENTRY_TRACES_SAMPLE_RATE'),

    // Taxa de amostragem de profiling (requer extensão Excimer; desativado por padrão).
    'profiles_sample_rate' => env('SENTRY_PROFILES_SAMPLE_RATE') === null
        ? null
        : (float) env('SENTRY_PROFILES_SAMPLE_RATE'),

];
