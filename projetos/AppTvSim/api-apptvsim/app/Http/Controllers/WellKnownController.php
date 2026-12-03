<?php

namespace App\Http\Controllers;

use Illuminate\Http\JsonResponse;

/**
 * Arquivos de verificação de App Links (Android) / Universal Links (iOS) —
 * precisam ficar exatamente em /.well-known/ deste domínio, servidos como
 * JSON, sem redirect. Ver config/deeplink.php: sem os valores reais
 * configurados, ambos respondem um payload válido que não associa nenhum
 * app (nunca fabricar fingerprint/team id).
 */
class WellKnownController extends Controller
{
    public function androidAssetLinks(): JsonResponse
    {
        $fingerprints = config('deeplink.android.sha256_cert_fingerprints');

        if (empty($fingerprints)) {
            return response()->json([]);
        }

        return response()->json([
            [
                'relation' => ['delegate_permission/common.handle_all_urls'],
                'target' => [
                    'namespace' => 'android_app',
                    'package_name' => config('deeplink.android.package_name'),
                    'sha256_cert_fingerprints' => $fingerprints,
                ],
            ],
        ]);
    }

    public function appleAppSiteAssociation(): JsonResponse
    {
        $teamId = config('deeplink.ios.team_id');
        $bundleId = config('deeplink.ios.bundle_id');

        if (empty($teamId) || empty($bundleId)) {
            return response()->json(['applinks' => ['apps' => [], 'details' => []]]);
        }

        return response()->json([
            'applinks' => [
                'apps' => [],
                'details' => [
                    [
                        'appID' => "{$teamId}.{$bundleId}",
                        // '/shorts/*' é o formato antigo (sem canal), mantido
                        // pra links já compartilhados; '/c/*/shorts/*' é o
                        // formato novo com o slug do canal — ver
                        // .specs/canais-multi-tenant-painel-inicial.md,
                        // §Deep link.
                        'paths' => ['/shorts/*', '/c/*/shorts/*', '/c/*/content/*', '/auth/google/complete'],
                    ],
                ],
            ],
        ]);
    }
}
