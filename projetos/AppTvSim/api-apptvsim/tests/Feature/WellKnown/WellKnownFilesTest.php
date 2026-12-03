<?php

namespace Tests\Feature\WellKnown;

use Tests\TestCase;

class WellKnownFilesTest extends TestCase
{
    public function test_assetlinks_sem_fingerprint_configurado_devolve_array_vazio(): void
    {
        config(['deeplink.android.sha256_cert_fingerprints' => []]);

        $response = $this->getJson('/.well-known/assetlinks.json');

        $response->assertStatus(200)->assertExactJson([]);
    }

    public function test_assetlinks_com_fingerprint_configurado_devolve_payload_real(): void
    {
        config([
            'deeplink.android.package_name' => 'br.com.tvsim.apptvsim',
            'deeplink.android.sha256_cert_fingerprints' => ['AA:BB:CC'],
        ]);

        $response = $this->getJson('/.well-known/assetlinks.json');

        $response->assertStatus(200)
            ->assertJsonPath('0.target.package_name', 'br.com.tvsim.apptvsim')
            ->assertJsonPath('0.target.sha256_cert_fingerprints.0', 'AA:BB:CC');
    }

    public function test_apple_app_site_association_sem_configuracao_nao_associa_nenhum_app(): void
    {
        config(['deeplink.ios.team_id' => null, 'deeplink.ios.bundle_id' => null]);

        $response = $this->getJson('/.well-known/apple-app-site-association');

        $response->assertStatus(200)
            ->assertJsonPath('applinks.apps', [])
            ->assertJsonPath('applinks.details', []);
    }

    public function test_apple_app_site_association_com_configuracao_associa_o_app(): void
    {
        config(['deeplink.ios.team_id' => 'TEAM123', 'deeplink.ios.bundle_id' => 'br.com.tvsim.apptvsim']);

        $response = $this->getJson('/.well-known/apple-app-site-association');

        $response->assertStatus(200)
            ->assertJsonPath('applinks.details.0.appID', 'TEAM123.br.com.tvsim.apptvsim')
            ->assertJsonPath('applinks.details.0.paths', ['/shorts/*', '/c/*/shorts/*', '/c/*/content/*', '/auth/google/complete']);
    }
}
