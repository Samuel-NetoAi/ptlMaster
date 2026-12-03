<?php

use App\Models\GoogleBrowserTransaction;
use App\Services\Auth\MailDeliveryConfiguration;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Schedule::call(function () {
    GoogleBrowserTransaction::where('expires_at', '<=', now())->delete();
})->hourly()->name('prune-google-browser-transactions');

Artisan::command('mail:diagnose', function () {
    $allowsDelivery = app(MailDeliveryConfiguration::class)->allowsDelivery();
    $this->line('environment_production='.(app()->isProduction() ? 'yes' : 'no'));
    $this->line('configuration_cached='.(app()->configurationIsCached() ? 'yes' : 'no'));
    $this->line('delivery_transport_allowed='.($allowsDelivery ? 'yes' : 'no'));
    $this->line('This checks effective configuration only; no connection or email is sent.');

    return $allowsDelivery ? 0 : 1;
})->purpose('Check mail transport configuration without sending mail or exposing credentials');
