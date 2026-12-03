<?php

namespace Tests\Feature;

use Tests\TestCase;

class GoogleBrowserReturnLinkTest extends TestCase
{
    public function test_android_button_targets_the_installed_package_without_authentication_data(): void
    {
        $this->withHeader('User-Agent', 'Mozilla/5.0 (Linux; Android 14) Chrome/130.0')
            ->get('/auth/google/result?code=private-code&state=private-state')
            ->assertOk()
            ->assertSee('href="intent://api-streaming.tvsimbrasil.com.br/auth/google/complete#Intent;scheme=https;package=com.tvsimbrasil.simplay;S.browser_fallback_url=https%3A%2F%2Fapi-streaming.tvsimbrasil.com.br%2Fauth%2Fgoogle%2Fcomplete;end"', false)
            ->assertDontSee('private-code')->assertDontSee('private-state')
            ->assertSee('você pode fechar esta página agora');
    }

    public function test_iphone_button_keeps_the_existing_https_universal_link(): void
    {
        $this->withHeader('User-Agent', 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)')
            ->get('/auth/google/result')->assertOk()
            ->assertSee('href="https://api-streaming.tvsimbrasil.com.br/auth/google/complete"', false)
            ->assertDontSee('intent://');
    }

    public function test_direct_visits_cannot_claim_google_was_confirmed(): void
    {
        $this->get('/auth/google/result?confirmed=true&success=1')->assertOk()
            ->assertSee('Continue no aplicativo')
            ->assertDontSee('Google confirmado!')
            ->assertDontSee('Identidade confirmada');
        $this->get('/auth/google/complete')->assertOk()->assertDontSee('Google confirmado!');
    }

    public function test_layout_assets_are_allowed_by_content_security_policy(): void
    {
        $response = $this->get('/auth/google/result')->assertOk();
        $policy = $response->headers->get('Content-Security-Policy');
        $this->assertStringContainsString("img-src 'self'", $policy);
        $this->assertStringContainsString("font-src 'self'", $policy);
        $this->assertStringContainsString("default-src 'none'", $policy);
    }
}
