<?php

return [
    'base_url' => env('PLAYER_TVSIM_BASE_URL', 'https://player.tvsimbrasil.com.br'),
    'api_key' => env('PLAYER_TVSIM_API_KEY'),

    // Verificação SSL do cliente HTTP. O certificado do servidor é válido
    // (Certbot, renovação automática) — não deve haver necessidade real de
    // desligar isso nem em dev. Mantido configurável por segurança/flexibilidade.
    'verify_ssl' => (bool) env('PLAYER_TVSIM_VERIFY_SSL', true),

    // TTL do token de reprodução, em segundos. Preserva o valor hoje
    // percebido pelo usuário (playback.signed_url_ttl_minutes = 120min =
    // 7200s) em vez de confiar no padrão da API (21600s/6h) — trocar esse
    // valor é decisão de produto, não efeito colateral da troca de provider.
    'playback_token_ttl_seconds' => (int) env('PLAYER_TVSIM_PLAYBACK_TOKEN_TTL_SECONDS', 7200),

    // Margem de segurança para renovar o token assinado em cache antes dele
    // expirar de fato — evita servir do cache uma URL cujo token pode
    // expirar nos próximos segundos de uma requisição em voo.
    'playback_token_refresh_margin_seconds' => (int) env('PLAYER_TVSIM_TOKEN_REFRESH_MARGIN_SECONDS', 300),

    // Visibilidade padrão dos vídeos criados por este adapter. 'private'
    // garante que a URL nunca funcione sem assinatura/TTL. Ver
    // .specs/video-provider-adapter-player-tvsim.md §3.7.
    'default_visibility' => env('PLAYER_TVSIM_DEFAULT_VISIBILITY', 'private'),
];
