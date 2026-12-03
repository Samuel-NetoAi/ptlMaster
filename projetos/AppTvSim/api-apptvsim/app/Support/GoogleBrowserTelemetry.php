<?php

namespace App\Support;

use Sentry\Breadcrumb;
use Sentry\Event;

class GoogleBrowserTelemetry
{
    private static function sensitive(): bool
    {
        return app()->bound('request') && (request()->is('auth/google/*') || request()->is('api/auth/google/browser/*'));
    }

    public static function event(Event $event): ?Event
    {
        // Suppress request/response bodies, query strings, breadcrumbs and spans
        // for this credential exchange. Safe operational logs remain local.
        return self::sensitive() ? null : $event;
    }

    public static function breadcrumb(Breadcrumb $breadcrumb): ?Breadcrumb
    {
        return self::sensitive() ? null : $breadcrumb;
    }
}
