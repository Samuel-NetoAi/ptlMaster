<?php

return [

    /*
    |--------------------------------------------------------------------
    | Deep links — App Links (Android) / Universal Links (iOS)
    |--------------------------------------------------------------------
    |
    | Config pros arquivos .well-known que verificam que este domínio pode
    | abrir o app diretamente. Valores vazios/nulos fazem os arquivos
    | responderem "nada configurado" (payload válido, sem associar app
    | nenhum) — nunca fabricar valor. Ver WellKnownController.
    |
    */

    'android' => [
        'package_name' => 'com.tvsimbrasil.simplay',

        // Fingerprint SHA-256 da chave de assinatura de produção (Play App
        // Signing, se for o caso — não a upload key local). Separado por
        // vírgula se houver mais de um. Confirmar o certificado da instalação
        // publicada, sem usar a chave de upload como substituta.
        'sha256_cert_fingerprints' => array_filter(array_map(
            'trim',
            explode(',', (string) env('ANDROID_ASSETLINKS_SHA256', ''))
        )),
    ],

    'ios' => [
        // Confirmar Team ID na conta Apple; nunca fabricar um valor padrão.
        'team_id' => env('APPLE_TEAM_ID'),
        'bundle_id' => env('APPLE_BUNDLE_ID'),
    ],

];
