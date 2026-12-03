<?php

return [
    'enabled' => env('GOOGLE_BROWSER_ENABLED', false),
    'client_id' => env('GOOGLE_BROWSER_CLIENT_ID'),
    'client_secret' => env('GOOGLE_BROWSER_CLIENT_SECRET'),
    'redirect_uri' => env('GOOGLE_BROWSER_REDIRECT_URI', 'https://api-streaming.tvsimbrasil.com.br/auth/google/callback'),
    'return_uri' => 'https://api-streaming.tvsimbrasil.com.br/auth/google/complete',
];
