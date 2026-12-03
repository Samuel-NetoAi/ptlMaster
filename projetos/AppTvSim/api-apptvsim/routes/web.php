<?php

use App\Http\Controllers\AccountDeletionController;
use App\Http\Controllers\ContentShareController;
use App\Http\Controllers\GoogleBrowserWebController;
use App\Http\Controllers\ShortsLandingController;
use App\Http\Controllers\WellKnownController;
use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

// Fallback público (sem auth) pro link de "Enviar" de um short — crawlers de
// preview (WhatsApp/Instagram) e quem abre sem o app instalado. Quando o app
// está instalado e o App Link/Universal Link verifica, o SO intercepta antes
// dessa rota ser alcançada.
Route::get('/shorts/{content}', [ShortsLandingController::class, 'show'])->name('shorts.show');

// Formato novo do link, com o slug do canal — ver
// .specs/canais-multi-tenant-painel-inicial.md, §Deep link. Aditiva: o link
// antigo acima continua funcionando pra quem já compartilhou.
Route::get('/c/{canalSlug}/shorts/{content}', [ShortsLandingController::class, 'showWithCanal'])
    ->where('canalSlug', '[a-z0-9\-]+')
    ->name('shorts.show.canal');

// Exclusão de conta pela web, sem precisar do app instalado — exigência das
// lojas (Google Play "Data deletion" / App Store 5.1.1(v)) de que o caminho
// seja alcançável por uma URL pública, inclusive pra quem desinstalou o app.
//
// Autentica com e-mail + senha (Auth::once, ver AccountDeletionController) —
// mesmo padrão do login, sem depender de nada que só existe dentro do app.
Route::middleware('throttle:account.delete')->group(function () {
    Route::get('/conta/excluir', [AccountDeletionController::class, 'show'])
        ->name('account.delete');
    Route::post('/conta/excluir', [AccountDeletionController::class, 'destroy'])
        ->name('account.delete.destroy');
});

Route::get('/.well-known/assetlinks.json', [WellKnownController::class, 'androidAssetLinks']);
Route::get('/.well-known/apple-app-site-association', [WellKnownController::class, 'appleAppSiteAssociation']);

Route::prefix('auth/google')->middleware('throttle:google.browser')->group(function () {
    Route::get('/browser/start', [GoogleBrowserWebController::class, 'start'])->name('google.browser.start');
    Route::get('/callback', [GoogleBrowserWebController::class, 'callback']);
    Route::get('/result', [GoogleBrowserWebController::class, 'result'])->name('google.browser.result');
    Route::get('/complete', [GoogleBrowserWebController::class, 'complete']);
});

// Prévia pública de VOD: apenas metadados publicados, sem mídia.
Route::get('/c/{canalSlug}/content/{uuid}', [ContentShareController::class, 'show'])
    ->where('canalSlug', '[a-z0-9\-]+')->middleware('throttle:resolve.content');
