<?php

namespace App\Http\Middleware;

use Closure;
use Fruitcake\Cors\CorsService;
use Illuminate\Http\Request;

/** Additional CORS for the OTT's exact API surface, never for admin or cookies. */
class SmartTvCors
{
    public function handle(Request $request, Closure $next)
    {
        $origin = $request->header('Origin');
        $origins = config('smart_tv.allowed_origins', []);
        if (! is_string($origin) || $origin === '*' || ! in_array($origin, $origins, true)) {
            return $next($request);
        }

        $method = $request->isMethod('OPTIONS')
            ? strtoupper((string) $request->header('Access-Control-Request-Method'))
            : $request->method();
        $path = $request->path();
        $public = ($method === 'GET' && preg_match('#^api/canais(?:/[A-Za-z0-9-]+)?$#D', $path))
            || ($method === 'POST' && in_array($path, ['api/auth/login', 'api/auth/refresh'], true));
        $protected = ($method === 'GET' && (
            in_array($path, ['api/auth/me', 'api/user/profiles', 'api/catalog', 'api/catalog/trending', 'api/catalog/new-releases', 'api/catalog/tags', 'api/catalog/search', 'api/progress'], true)
            || preg_match('#^api/(?:content|progress)/[A-Za-z0-9-]+$#D', $path)
            || preg_match('#^api/catalog/category/[A-Za-z0-9-]+$#D', $path)
        )) || ($method === 'POST' && (
            $path === 'api/auth/logout'
            || preg_match('#^api/playback/[A-Za-z0-9-]+(?:/episodes/[A-Za-z0-9-]+)?/url$#D', $path)
        )) || (in_array($method, ['PUT', 'DELETE'], true) && preg_match('#^api/progress/[A-Za-z0-9-]+$#D', $path));

        if (! $public && ! $protected) {
            return $next($request);
        }

        // No mutation of global cors config/service: safe across consecutive requests.
        $cors = new CorsService([
            'allowedOrigins' => [$origin],
            'allowedMethods' => ['GET', 'POST', 'PUT', 'DELETE'],
            'allowedHeaders' => ['Authorization', 'Content-Type', 'X-Canal', 'X-Profile', 'Accept'],
            'exposedHeaders' => ['Retry-After'],
            'supportsCredentials' => false,
            'maxAge' => 0,
        ]);
        if ($cors->isPreflightRequest($request)) {
            $response = $cors->handlePreflightRequest($request);
            $cors->varyHeader($response, 'Origin');

            return $response;
        }

        // Block cookie-assisted access even when an opaque Origin was explicitly enabled.
        // A Bearer string alone is not authentication: Sanctum validates it downstream.
        if ($request->hasHeader('Cookie') || ($protected && ! $request->bearerToken())) {
            $response = response()->json(['error' => ['code' => 'UNAUTHENTICATED', 'message' => 'Use autenticação Bearer sem cookies.', 'details' => null]], 401);
        } else {
            $response = $next($request);
        }
        $response->headers->remove('Set-Cookie');
        $cors->varyHeader($response, 'Origin');

        return $cors->addActualRequestHeaders($response, $request);
    }
}
