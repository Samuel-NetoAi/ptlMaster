<?php

return [
    'login' => [
        // Valores configuráveis por ambiente. O teto por origem é apenas uma
        // proteção contra varredura ampla; a conta continua sendo a unidade
        // principal para que usuários atrás do mesmo proxy/NAT não disputem
        // as mesmas poucas tentativas.
        'source_per_minute' => (int) env('AUTH_LOGIN_SOURCE_PER_MINUTE', 300),
        'account_source_per_minute' => (int) env('AUTH_LOGIN_ACCOUNT_SOURCE_PER_MINUTE', 10),
        'account_per_minute' => (int) env('AUTH_LOGIN_ACCOUNT_PER_MINUTE', 20),
        'account_per_hour' => (int) env('AUTH_LOGIN_ACCOUNT_PER_HOUR', 100),
    ],
];
