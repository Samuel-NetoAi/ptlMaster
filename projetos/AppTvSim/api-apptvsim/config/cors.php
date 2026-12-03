<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Cross-Origin Resource Sharing (CORS) Configuration
    |--------------------------------------------------------------------------
    |
    | O app Flutter usa Bearer token (Authorization header) e não é afetado
    | por CORS — isso só importa para clientes de browser (ex.: o futuro
    | painel admin web). Sem esse arquivo, o Laravel cai no default do
    | framework (allowed_origins: '*'), que nunca foi uma decisão consciente
    | do time. Fechado por padrão; liste as origins reais via
    | CORS_ALLOWED_ORIGINS quando o admin web tiver domínio definido.
    |
    */

    'paths' => ['api/*', 'sanctum/csrf-cookie'],

    'allowed_methods' => ['*'],

    'allowed_origins' => array_filter(explode(',', env(
        'CORS_ALLOWED_ORIGINS',
        'http://localhost:3000,http://127.0.0.1:3000'
    ))),

    'allowed_origins_patterns' => [],

    'allowed_headers' => ['*'],

    // Clientes web (ex.: app de Smart TV) precisam ler o Retry-After do 429
    // da renovação de playback; sem expor, o browser esconde o header.
    'exposed_headers' => ['Retry-After'],

    'max_age' => 0,

    'supports_credentials' => false,

];
