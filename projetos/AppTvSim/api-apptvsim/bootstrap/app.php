<?php

use App\Http\Middleware\ClearCanalContext;
use App\Http\Middleware\EnsureAccessAbility;
use App\Http\Middleware\EnsureUserIsAdmin;
use App\Http\Middleware\EnsureUserIsNotBanned;
use App\Http\Middleware\LogRequestMetrics;
use App\Http\Middleware\ResolveAccountProfile;
use App\Http\Middleware\ResolveCanal;
use App\Http\Middleware\SmartTvCors;
use App\Services\Video\PlaybackUnavailableException;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Sentry\Laravel\Integration;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
        apiPrefix: 'api',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->prepend(SmartTvCors::class);

        // API pura — nunca redireciona para login; AuthenticationException vira 401 JSON
        $middleware->redirectGuestsTo(fn () => null);
        $middleware->alias([
            'admin' => EnsureUserIsAdmin::class,
            'not_banned' => EnsureUserIsNotBanned::class,
            // Bloqueia refresh tokens em rotas de recurso (separa access de refresh).
            'token.access' => EnsureAccessAbility::class,
            'resolve.canal' => ResolveCanal::class,
            'resolve.profile' => ResolveAccountProfile::class,
            'clear.canal' => ClearCanalContext::class,
        ]);

        // Loga métricas (latência, status, request_id) de toda requisição da API.
        $middleware->appendToGroup('api', LogRequestMetrics::class);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        // Reporta exceptions não tratadas ao Sentry (no-op se SENTRY_LARAVEL_DSN vazio).
        Integration::handles($exceptions);

        // Exceptions "esperadas" (fluxo de negócio) não geram alerta/ruído no Sentry.
        $exceptions->dontReport([
            PlaybackUnavailableException::class,
            ValidationException::class,
            AuthenticationException::class,
            AuthorizationException::class,
            ModelNotFoundException::class,
            NotFoundHttpException::class,
        ]);

        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*'),
        );

        $exceptions->render(function (PlaybackUnavailableException $e, Request $request) {
            if ($request->is('api/*')) {
                return response()->json([
                    'error' => [
                        'code' => 'PLAYBACK_UNAVAILABLE',
                        'message' => 'Este conteúdo está temporariamente indisponível.',
                        'details' => null,
                    ],
                ], 503);
            }
        });

        $exceptions->render(function (ValidationException $e, Request $request) {
            if ($request->is('api/*')) {
                return response()->json([
                    'error' => [
                        'code' => 'VALIDATION_ERROR',
                        'message' => $e->getMessage(),
                        'details' => $e->errors(),
                    ],
                ], 422);
            }
        });

        $exceptions->render(function (ThrottleRequestsException $e, Request $request) {
            if ($request->is('api/*')) {
                return response()->json([
                    'error' => [
                        'code' => 'TOO_MANY_REQUESTS',
                        'message' => 'Muitas tentativas. Tente novamente em breve.',
                        'details' => null,
                    ],
                ], 429)->withHeaders($e->getHeaders());
            }
        });

        $exceptions->render(function (AuthenticationException $e, Request $request) {
            if ($request->is('api/*')) {
                return response()->json([
                    'error' => [
                        'code' => 'UNAUTHENTICATED',
                        'message' => 'Token inválido ou ausente.',
                        'details' => null,
                    ],
                ], 401);
            }
        });

        // ModelNotFoundException já chega aqui convertida em NotFoundHttpException
        // (Handler::prepareException roda antes dos render callbacks) — sem isso,
        // a mensagem padrão do Laravel vaza o namespace interno (ex.: "No query
        // results for model [App\Models\Content] {uuid}").
        $exceptions->render(function (NotFoundHttpException $e, Request $request) {
            if ($request->is('api/*')) {
                return response()->json([
                    'error' => [
                        'code' => 'NOT_FOUND',
                        'message' => 'Recurso não encontrado.',
                        'details' => null,
                    ],
                ], 404);
            }
        });
    })->create();
