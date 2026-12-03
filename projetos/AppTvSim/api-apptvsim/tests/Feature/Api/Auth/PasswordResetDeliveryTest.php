<?php

namespace Tests\Feature\Api\Auth;

use App\Models\PasswordResetCode;
use App\Models\User;
use App\Services\Auth\MailDeliveryConfiguration;
use App\Services\Auth\PasswordResetCodeBroker;
use Illuminate\Contracts\Notifications\Dispatcher;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class PasswordResetDeliveryTest extends TestCase
{
    use RefreshDatabase;

    public function test_production_refuses_non_delivery_configuration_for_any_email(): void
    {
        $this->app['env'] = 'production';
        config(['mail.default' => 'log']);
        Notification::fake();
        $user = User::factory()->create();
        foreach ([$user->email, 'unknown@example.com'] as $email) {
            $this->postJson('/api/auth/forgot-password', compact('email'))
                ->assertStatus(503)->assertJsonPath('error.code', 'PASSWORD_RESET_MAIL_UNAVAILABLE');
        }
        Notification::assertNothingSent();
        $this->assertDatabaseCount('password_reset_codes', 0);
    }

    public function test_production_allows_delivery_transport(): void
    {
        $this->app['env'] = 'production';
        config(['mail.default' => 'smtp']);
        Notification::fake();
        $user = User::factory()->create();
        $this->postJson('/api/auth/forgot-password', ['email' => $user->email])->assertOk();
        Notification::assertCount(1);
    }

    public function test_composite_transports_reject_discarding_fallbacks_and_cycles(): void
    {
        config(['mail.mailers.check' => ['transport' => 'failover', 'mailers' => ['smtp', 'log']]]);
        $configuration = app(MailDeliveryConfiguration::class);
        $this->assertFalse($configuration->allowsDelivery('check'));
        config(['mail.mailers.check.mailers' => ['smtp', 'check']]);
        $this->assertFalse($configuration->allowsDelivery('check'));
        config(['mail.mailers.check.mailers' => ['smtp', 'postmark']]);
        $this->assertTrue($configuration->allowsDelivery('check'));
        config(['mail.mailers.check.transport' => 'roundrobin']);
        $this->assertTrue($configuration->allowsDelivery('check'));
        foreach (['array', 'log', 'missing'] as $name) {
            $this->assertFalse($configuration->allowsDelivery($name));
        }
    }

    public function test_send_failure_does_not_throttle_retry(): void
    {
        $user = User::factory()->create();
        $dispatcher = \Mockery::mock(Dispatcher::class);
        $dispatcher->shouldReceive('send')->once()->andThrow(new \RuntimeException('Transport failed'));
        $this->app->instance(Dispatcher::class, $dispatcher);
        try {
            app(PasswordResetCodeBroker::class)->sendCode($user);
            $this->fail('Expected transport failure');
        } catch (\RuntimeException $error) {
            $this->assertSame('Transport failed', $error->getMessage());
        }
        $this->assertDatabaseCount('password_reset_codes', 0);
        $fake = Notification::fake();
        $this->app->instance(Dispatcher::class, $fake);
        app(PasswordResetCodeBroker::class)->sendCode($user);
        Notification::assertCount(1);
    }

    public function test_failed_send_preserves_a_newer_concurrent_record(): void
    {
        $user = User::factory()->create();
        $dispatcher = \Mockery::mock(Dispatcher::class);
        $dispatcher->shouldReceive('send')->once()->andReturnUsing(function () use ($user) {
            PasswordResetCode::where('email', $user->email)->update(['code_hash' => 'newer-hash']);
            throw new \RuntimeException('Transport failed');
        });
        $this->app->instance(Dispatcher::class, $dispatcher);
        try {
            app(PasswordResetCodeBroker::class)->sendCode($user);
            $this->fail('Expected transport failure');
        } catch (\RuntimeException) {
            $this->assertSame('newer-hash', PasswordResetCode::find($user->email)->code_hash);
        }
    }

    public function test_diagnostic_does_not_expose_configuration_secrets_or_send_mail(): void
    {
        Notification::fake();
        config(['mail.default' => 'smtp', 'mail.mailers.smtp.password' => 'SECRET-SENTINEL',
            'mail.mailers.smtp.url' => 'smtp://secret:secret@private.example.com']);
        $this->artisan('mail:diagnose')->expectsOutput('delivery_transport_allowed=yes')->assertSuccessful();
        $this->assertStringNotContainsString('SECRET-SENTINEL', Artisan::output());
        $this->assertStringNotContainsString('private.example.com', Artisan::output());
        Notification::assertNothingSent();
        config(['mail.default' => 'log']);
        $this->artisan('mail:diagnose')->expectsOutput('delivery_transport_allowed=no')->assertExitCode(1);
    }
}
