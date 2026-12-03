<?php

return [
    'signed_url_ttl_minutes' => env('PLAYBACK_SIGNED_URL_TTL_MINUTES', 120),
    'hls_url_template' => env('PLAYBACK_HLS_URL_TEMPLATE', ''),
    'allow_demo_fallback' => env('PLAYBACK_ALLOW_DEMO_FALLBACK', false),
    'fallback_urls' => [
        'auto' => env('PLAYBACK_FALLBACK_HLS_URL', ''),
        '1080p' => env('PLAYBACK_FALLBACK_HLS_URL_1080P'),
        '720p' => env('PLAYBACK_FALLBACK_HLS_URL_720P'),
        '480p' => env('PLAYBACK_FALLBACK_HLS_URL_480P'),
        '360p' => env('PLAYBACK_FALLBACK_HLS_URL_360P'),
    ],
];
