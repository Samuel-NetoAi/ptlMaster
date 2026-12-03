<?php

return [
    // 'player_tvsim' é o único provider. Sem default: se a variável não estiver
    // configurada, VideoServiceProvider lança um erro claro em vez de assumir
    // um valor silenciosamente.
    'provider' => env('VIDEO_PROVIDER'),
];
