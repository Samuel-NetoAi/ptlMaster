<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Mailgun, Postmark, AWS and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'key' => env('POSTMARK_API_KEY'),
    ],

    'resend' => [
        'key' => env('RESEND_API_KEY'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

    // Login social — audiences esperadas ao verificar id_token (ver
    // App\Services\Auth\SocialAuthService). 'google' usa o Web Client ID
    // (serverClientId no app); 'apple' reaproveita APPLE_BUNDLE_ID, já usado
    // por deeplink/Universal Links.
    'google' => [
        'client_id' => env('GOOGLE_OAUTH_CLIENT_ID'),
    ],

    'apple' => [
        'bundle_id' => env('APPLE_BUNDLE_ID'),
    ],

];
