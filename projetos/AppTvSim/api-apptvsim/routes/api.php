<?php

use App\Http\Controllers\Api\AccountProfilesController;
use App\Http\Controllers\Api\Admin\AdminAuthController;
use App\Http\Controllers\Api\Admin\AdminCanalController;
use App\Http\Controllers\Api\Admin\AdminCanalThemeController;
use App\Http\Controllers\Api\Admin\AdminCategoryController;
use App\Http\Controllers\Api\Admin\AdminContentController;
use App\Http\Controllers\Api\Admin\AdminDashboardController;
use App\Http\Controllers\Api\Admin\AdminEpisodeController;
use App\Http\Controllers\Api\Admin\AdminHorarioController;
use App\Http\Controllers\Api\Admin\AdminSeasonController;
use App\Http\Controllers\Api\Admin\AdminShortFeedbackController;
use App\Http\Controllers\Api\Admin\AdminShortsController;
use App\Http\Controllers\Api\Admin\AdminUploadController;
use App\Http\Controllers\Api\Admin\AdminUserController;
use App\Http\Controllers\Api\Admin\AdminVideoLibraryController;
use App\Http\Controllers\Api\Auth\AuthController;
use App\Http\Controllers\Api\Auth\GoogleBrowserController;
use App\Http\Controllers\Api\Auth\InvitationController;
use App\Http\Controllers\Api\CanalController;
use App\Http\Controllers\Api\CatalogController;
use App\Http\Controllers\Api\CommunityController;
use App\Http\Controllers\Api\CommunityPostController;
use App\Http\Controllers\Api\ContentController;
use App\Http\Controllers\Api\CreatorProfileController;
use App\Http\Controllers\Api\HealthCheckController;
use App\Http\Controllers\Api\LinhaCommentController;
use App\Http\Controllers\Api\LinhaController;
use App\Http\Controllers\Api\PlaybackController;
use App\Http\Controllers\Api\ProgressController;
use App\Http\Controllers\Api\ResolveController;
use App\Http\Controllers\Api\ScheduleController;
use App\Http\Controllers\Api\ShortCommentController;
use App\Http\Controllers\Api\ShortFavoritesController;
use App\Http\Controllers\Api\ShortSafetyController;
use App\Http\Controllers\Api\ShortsController;
use App\Http\Controllers\Api\UserSettingsController;
use App\Http\Controllers\Api\WatchlistController;
use App\Http\Controllers\ContentShareController;
use Illuminate\Support\Facades\Route;

Route::get('/health', HealthCheckController::class);

// Painel de canais — público, sem auth, sem contexto de canal (item 1 do
// roadmap; ver .specs/canais-multi-tenant-painel-inicial.md). O grid inicial
// do app (pré-login) consome isso.
Route::prefix('canais')->middleware('throttle:canais.public')->group(function () {
    Route::get('/', [CanalController::class, 'index']);
    Route::get('/{idOrSlug}', [CanalController::class, 'show'])
        ->where('idOrSlug', '[A-Za-z0-9\-]+');
});

// Resolver de deep link — público, sem auth, sem contexto de canal (item 4
// do roadmap; ver .specs/canais-multi-tenant-painel-inicial.md). Fallback
// pra links compartilhados sem o slug do canal no path.
Route::get('/resolve/content/{uuid}', [ResolveController::class, 'content'])
    ->middleware('throttle:resolve.content');

// Leitura pública do catálogo publicado. Alimenta os canais parceiros que
// não exigem login no launcher; somente a prévia curta pode acompanhar os
// metadados. Reprodução completa e dados pessoais permanecem protegidos.
// As rotas autenticadas abaixo preservam watchlist e progresso.
Route::prefix('public')->middleware(['resolve.canal', 'throttle:catalog.public'])->group(function () {
    Route::get('/catalog/tags', [CatalogController::class, 'tags']);
    Route::get('/catalog/trending', [CatalogController::class, 'trending']);
    Route::get('/catalog/new-releases', [CatalogController::class, 'newReleases']);
    Route::get('/catalog/search', [CatalogController::class, 'search']);
    Route::get('/catalog/category/{slug}', [CatalogController::class, 'category']);
    Route::get('/catalog', [CatalogController::class, 'index']);
    Route::get('/content/{contentId}', [ContentController::class, 'show']);
    Route::get('/schedule', [ScheduleController::class, 'index']);
});

Route::prefix('auth')->group(function () {
    Route::prefix('google/browser')->middleware('throttle:google.browser')->group(function () {
        Route::post('/start', [GoogleBrowserController::class, 'start'])->middleware('throttle:google.browser.start');
        Route::post('/complete', [GoogleBrowserController::class, 'complete']);
        Route::post('/cancel', [GoogleBrowserController::class, 'cancel']);
        Route::post('/link-code', [GoogleBrowserController::class, 'linkCode'])->middleware('throttle:google.browser.start');
    });

    Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:auth.register');
    Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:auth.login');
    Route::post('/refresh', [AuthController::class, 'refresh'])->middleware('throttle:auth.refresh');
    Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])->middleware('throttle:auth.forgot_password');
    Route::post('/reset-password', [AuthController::class, 'resetPassword'])->middleware('throttle:auth.reset_password');
    // Login social — ver .specs/login-social-google-apple.md. id_token é
    // verificado no backend (JWKS), nunca confiado só porque o app mandou.
    Route::post('/social/google', [AuthController::class, 'loginWithGoogle'])->middleware('throttle:auth.social');
    Route::post('/social/apple', [AuthController::class, 'loginWithApple'])->middleware('throttle:auth.social');
    Route::get('/invitation/check', [InvitationController::class, 'check'])->middleware('throttle:auth.invitation');
    Route::post('/invitation/accept', [InvitationController::class, 'accept'])->middleware('throttle:auth.invitation');

    // throttle no fim do array: precisa rodar DEPOIS do auth:sanctum pra
    // chavear pelo usuário — ver user.data em AppServiceProvider.
    Route::middleware(['auth:sanctum', 'token.access', 'throttle:user.data'])->group(function () {
        Route::post('/logout', [AuthController::class, 'logout']);
        Route::get('/me', [AuthController::class, 'me']);
    });
});

// Escopadas por canal — catálogo/conteúdo/shorts/playback/progress/
// watchlist/comunidades/Linha. `resolve.canal` exige o header `X-Canal` e
// popula o CanalContext que CanalScope usa pra filtrar automaticamente todo
// model com BelongsToCanal (ver .specs/canais-multi-tenant-painel-inicial.md,
// §Modelo de tenancy). Comunidades/Linha entraram neste grupo na Fase 2
// (07/08) — só `/user/*` continua fora, conta de usuário é global.
Route::middleware(['auth:sanctum', 'not_banned', 'token.access', 'resolve.profile', 'resolve.canal'])->group(function () {
    Route::get('/watchlist', [WatchlistController::class, 'index']);
    Route::post('/watchlist', [WatchlistController::class, 'store'])
        ->middleware('throttle:user.data');
    Route::delete('/watchlist/{contentId}', [WatchlistController::class, 'destroy'])
        ->middleware('throttle:user.data');
    Route::get('/watchlist/check/{contentId}', [WatchlistController::class, 'check']);

    Route::prefix('catalog')->group(function () {
        Route::get('/tags', [CatalogController::class, 'tags']);
        Route::get('/trending', [CatalogController::class, 'trending']);
        Route::get('/new-releases', [CatalogController::class, 'newReleases']);
        Route::get('/search', [CatalogController::class, 'search']);
        Route::get('/', [CatalogController::class, 'index']);
        Route::get('/category/{slug}', [CatalogController::class, 'category']);
    });

    Route::get('/content/{content}', [ContentController::class, 'show']);
    Route::get('/schedule', [ScheduleController::class, 'index']);
    Route::get('/shorts/feed', [ShortsController::class, 'feed']);
    Route::get('/creators/{uuid}', [CreatorProfileController::class, 'show']);
    Route::get('/creators/{uuid}/shorts', [CreatorProfileController::class, 'shorts']);
    Route::post('/creators/{uuid}/follow', [CreatorProfileController::class, 'follow'])->middleware('throttle:social.reaction');
    Route::delete('/creators/{uuid}/follow', [CreatorProfileController::class, 'unfollow'])->middleware('throttle:social.reaction');
    Route::put('/shorts/{contentId}/interest', [ShortSafetyController::class, 'interest'])->middleware('throttle:social.reaction');
    Route::post('/shorts/{contentId}/report', [ShortSafetyController::class, 'report'])->middleware('throttle:social.report');
    Route::delete('/shorts/{contentId}/interest', [ShortSafetyController::class, 'clearInterest'])->middleware('throttle:social.reaction');
    Route::delete('/shorts/{contentId}/report', [ShortSafetyController::class, 'withdrawReport'])->middleware('throttle:social.report');
    Route::get('/shorts/favorites', [ShortFavoritesController::class, 'index']);
    Route::put('/shorts/{contentId}/favorite', [ShortFavoritesController::class, 'store'])->middleware('throttle:social.reaction');
    Route::delete('/shorts/{contentId}/favorite', [ShortFavoritesController::class, 'destroy'])->middleware('throttle:social.reaction');
    Route::get('/shorts/{content}', [ShortsController::class, 'show']);
    Route::post('/shorts/{content}/like', [ShortsController::class, 'toggleLike'])
        ->middleware('throttle:social.reaction');
    Route::post('/shorts/{content}/view', [ShortsController::class, 'registerView'])
        ->middleware('throttle:social.reaction');
    Route::get('/shorts/{content}/comments', [ShortCommentController::class, 'index']);
    Route::post('/shorts/{content}/comments', [ShortCommentController::class, 'store'])
        ->middleware('throttle:social.write');
    Route::post('/shorts/comments/{comment}/like', [ShortCommentController::class, 'toggleLike'])
        ->middleware('throttle:social.reaction');
    Route::post('/shorts/comments/{comment}/report', [ShortCommentController::class, 'report'])
        ->middleware('throttle:social.report');
    Route::delete('/shorts/comments/{comment}', [ShortCommentController::class, 'destroy'])
        ->middleware('throttle:social.write');
    // Filme e episódio dividem o mesmo limiter de propósito (balde único por
    // usuário) — ver playback.resolve em AppServiceProvider.
    Route::post('/playback/{contentId}/url', [PlaybackController::class, 'movieUrl'])
        ->middleware('throttle:playback.resolve');
    Route::post('/playback/{contentId}/episodes/{episodeId}/url', [PlaybackController::class, 'episodeUrl'])
        ->middleware('throttle:playback.resolve');
    Route::get('/progress', [ProgressController::class, 'index']);
    Route::get('/progress/{contentId}', [ProgressController::class, 'show']);
    // Teto generoso: o player salva progresso a cada 10s (~6/min por sessão).
    Route::put('/progress/{contentId}', [ProgressController::class, 'update'])
        ->middleware('throttle:user.data');
    Route::delete('/progress/{contentId}', [ProgressController::class, 'destroy'])
        ->middleware('throttle:user.data');

    Route::get('/communities', [CommunityController::class, 'index']);
    Route::post('/communities', [CommunityController::class, 'store'])
        ->middleware('throttle:social.write');
    Route::get('/communities/{community}', [CommunityController::class, 'show']);
    Route::put('/communities/{community}', [CommunityController::class, 'update'])
        ->middleware('throttle:social.write');
    Route::post('/communities/{community}/join', [CommunityController::class, 'join'])
        ->middleware('throttle:social.write');
    // Limiter proprio, mais apertado: e oraculo de enumeracao de e-mail, nao
    // so spam — ver community.invite em AppServiceProvider.
    Route::post('/communities/{community}/invite', [CommunityController::class, 'invite'])
        ->middleware('throttle:community.invite');

    Route::post('/communities/{community}/posts', [CommunityPostController::class, 'store'])
        ->middleware('throttle:social.write');
    Route::get('/communities/{community}/posts', [CommunityPostController::class, 'index']);
    Route::get('/communities/{community}/posts/trending', [CommunityPostController::class, 'trending']);
    Route::post('/communities/{community}/posts/{post}/view', [CommunityPostController::class, 'registerView'])
        ->middleware('throttle:social.reaction');

    Route::get('/linha/feed', [LinhaController::class, 'feed']);
    Route::post('/linha/{post}/like', [LinhaController::class, 'toggleLike'])
        ->middleware('throttle:social.reaction');
    Route::get('/linha/{post}/comments', [LinhaCommentController::class, 'index']);
    Route::post('/linha/{post}/comments', [LinhaCommentController::class, 'store'])
        ->middleware('throttle:social.write');
    Route::post('/linha/comments/{comment}/like', [LinhaCommentController::class, 'toggleLike'])
        ->middleware('throttle:social.reaction');
    Route::post('/linha/comments/{comment}/report', [LinhaCommentController::class, 'report'])
        ->middleware('throttle:social.report');
    Route::delete('/linha/comments/{comment}', [LinhaCommentController::class, 'destroy'])
        ->middleware('throttle:social.write');
});

// Não escopadas por canal — conta de usuário é global.
Route::middleware(['auth:sanctum', 'not_banned', 'token.access'])->group(function () {
    // Perfis pertencem à conta, independentemente de canal ou dispositivo.
    Route::get('/user/profiles', [AccountProfilesController::class, 'index']);
    Route::post('/user/profiles', [AccountProfilesController::class, 'store'])->middleware('throttle:user.data');
    Route::patch('/user/profiles/{profileId}', [AccountProfilesController::class, 'update'])->middleware('throttle:user.data');
    Route::delete('/user/profiles/{profileId}', [AccountProfilesController::class, 'destroy'])->middleware('throttle:user.data');
    Route::post('/user/profiles/{profileId}/avatar', [AccountProfilesController::class, 'avatar'])->middleware('throttle:user.avatar');
    Route::get('/user/profile', [UserSettingsController::class, 'showProfile'])->middleware('resolve.profile');
    Route::put('/user/profile', [UserSettingsController::class, 'updateProfile'])
        ->middleware('throttle:user.data');
    // As duas rotas de confirmação de senha dividem o mesmo limiter de
    // propósito (balde único por usuário) — ver user.password_confirm em
    // AppServiceProvider.
    Route::put('/user/password', [UserSettingsController::class, 'updatePassword'])
        ->middleware('throttle:user.password_confirm');
    Route::post('/user/avatar', [UserSettingsController::class, 'updateAvatar'])->middleware('throttle:user.avatar');
    Route::delete('/user/account', [UserSettingsController::class, 'destroyAccount'])
        ->middleware('throttle:user.password_confirm');
});

// Auth do admin — público (login/refresh) ou só auth:sanctum (logout/me)
// Sem middleware 'admin': essas rotas bootstrapam a sessão admin
Route::prefix('admin/auth')->group(function () {
    Route::post('/login', [AdminAuthController::class, 'login'])->middleware('throttle:admin.auth.login');
    Route::post('/refresh', [AdminAuthController::class, 'refresh'])->middleware('throttle:admin.auth.refresh');

    Route::middleware(['auth:sanctum', 'token.access', 'throttle:admin.api'])->group(function () {
        Route::post('/logout', [AdminAuthController::class, 'logout']);
        Route::get('/me', [AdminAuthController::class, 'me']);
    });
});

Route::prefix('admin/upload')->middleware(['auth:sanctum', 'admin', 'not_banned', 'token.access', 'clear.canal', 'throttle:admin.api'])->group(function () {
    // Escrita (cria vídeo no provider ativo / vincula) — editor e super_admin.
    Route::middleware('admin:super_admin,editor')->group(function () {
        Route::post('/session', [AdminUploadController::class, 'createSession']);
        Route::patch('/link', [AdminUploadController::class, 'link']);
    });
});

// throttle:admin.api no fim do array — precisa rodar depois do auth:sanctum
// pra chavear pelo admin. Cobre todas as rotas do grupo de uma vez.
Route::prefix('admin')->middleware(['auth:sanctum', 'admin', 'not_banned', 'token.access', 'clear.canal', 'throttle:admin.api'])->group(function () {
    // ── Leitura (qualquer admin, inclui viewer) ──────────────────────────────
    // Dashboard de métricas
    Route::get('/dashboard', [AdminDashboardController::class, 'index']);
    // Canais em que o ator pode escrever — alimenta o seletor de canal dos
    // formulários de criação de conteúdo/short (admin-apptvsim).
    Route::get('/canais', [CanalController::class, 'adminIndex']);
    Route::get('/canais/{canalUuid}/theme', [AdminCanalThemeController::class, 'show']);
    Route::get('/categories', [AdminCategoryController::class, 'index']);
    Route::get('/contents', [AdminContentController::class, 'index']);
    Route::get('/contents/{uuid}', [AdminContentController::class, 'show']);
    Route::get('/contents/{contentUuid}/seasons', [AdminSeasonController::class, 'index']);
    Route::get('/contents/{contentUuid}/seasons/{seasonUuid}', [AdminSeasonController::class, 'show']);
    Route::get('/contents/{contentUuid}/seasons/{seasonUuid}/episodes', [AdminEpisodeController::class, 'index']);
    Route::get('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/{episodeUuid}', [AdminEpisodeController::class, 'show']);
    Route::get('/shorts', [AdminShortsController::class, 'index']);
    Route::get('/shorts/feedback-summary', [AdminShortFeedbackController::class, 'summary']);
    Route::get('/shorts/{uuid}', [AdminShortsController::class, 'show']);
    Route::get('/shorts/{uuid}/preview', [AdminShortsController::class, 'preview']);
    // Organização de vídeo (biblioteca do provider ativo) — ver .specs/admin-apptvsim-video-provider-impacto.md
    Route::get('/videos', [AdminVideoLibraryController::class, 'index']);
    Route::get('/videos/{id}/preview', [AdminVideoLibraryController::class, 'preview']);
    // Busca global de episódio (não aninhada por temporada) — só para o
    // picker de "vincular a existente" da tela de organização de vídeo.
    Route::get('/episodes', [AdminEpisodeController::class, 'search']);
    // Grade de programação do Ao Vivo — ver .specs/grade-ao-vivo-horarios.md
    Route::get('/horarios', [AdminHorarioController::class, 'index']);

    // ── Escrita de catálogo/shorts (editor e super_admin) ────────────────────
    Route::middleware('admin:super_admin,editor')->group(function () {
        // Aparência multitenant — rascunho revisável antes da publicação.
        Route::post('/canais/{canalUuid}/theme/draft/template', [AdminCanalThemeController::class, 'createTemplateDraft']);
        Route::put('/canais/{canalUuid}/theme/draft', [AdminCanalThemeController::class, 'saveDraft']);
        Route::post('/canais/{canalUuid}/theme/publish', [AdminCanalThemeController::class, 'publish']);
        Route::post('/canais/{canalUuid}/logo', [AdminCanalController::class, 'uploadLogo']);

        // Editorias/carrosséis do catálogo
        Route::post('/categories', [AdminCategoryController::class, 'store']);
        Route::put('/categories/{uuid}', [AdminCategoryController::class, 'update']);
        // Catálogo
        Route::post('/contents', [AdminContentController::class, 'store']);
        Route::put('/contents/{uuid}', [AdminContentController::class, 'update']);
        Route::delete('/contents/{uuid}', [AdminContentController::class, 'destroy']);
        Route::post('/contents/{uuid}/restore', [AdminContentController::class, 'restore']);
        Route::patch('/contents/{uuid}/publish', [AdminContentController::class, 'publish']);
        Route::patch('/contents/{uuid}/unpublish', [AdminContentController::class, 'unpublish']);
        Route::post('/contents/{uuid}/thumbnail', [AdminContentController::class, 'uploadThumbnail']);
        Route::post('/contents/{uuid}/banner', [AdminContentController::class, 'uploadBanner']);
        Route::post('/contents/{uuid}/title-artwork', [AdminContentController::class, 'uploadTitleArtwork']);

        // Grade de programação do Ao Vivo
        Route::post('/horarios', [AdminHorarioController::class, 'store']);
        Route::put('/horarios/{uuid}', [AdminHorarioController::class, 'update']);
        Route::delete('/horarios/{uuid}', [AdminHorarioController::class, 'destroy']);

        // Temporadas
        Route::post('/contents/{contentUuid}/seasons', [AdminSeasonController::class, 'store']);
        Route::patch('/contents/{contentUuid}/seasons/reorder', [AdminSeasonController::class, 'reorder']);
        Route::put('/contents/{contentUuid}/seasons/{seasonUuid}', [AdminSeasonController::class, 'update']);
        Route::delete('/contents/{contentUuid}/seasons/{seasonUuid}', [AdminSeasonController::class, 'destroy']);
        Route::post('/contents/{contentUuid}/seasons/{seasonUuid}/restore', [AdminSeasonController::class, 'restore']);

        // Episódios
        Route::post('/contents/{contentUuid}/seasons/{seasonUuid}/episodes', [AdminEpisodeController::class, 'store']);
        Route::patch('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/reorder', [AdminEpisodeController::class, 'reorder']);
        Route::put('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/{episodeUuid}', [AdminEpisodeController::class, 'update']);
        Route::delete('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/{episodeUuid}', [AdminEpisodeController::class, 'destroy']);
        Route::post('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/{episodeUuid}/restore', [AdminEpisodeController::class, 'restore']);
        Route::post('/contents/{contentUuid}/seasons/{seasonUuid}/episodes/{episodeUuid}/thumbnail', [AdminEpisodeController::class, 'uploadThumbnail']);

        // Shorts
        Route::post('/shorts', [AdminShortsController::class, 'store']);
        Route::patch('/shorts/reorder', [AdminShortsController::class, 'reorder']);
        Route::put('/shorts/{uuid}', [AdminShortsController::class, 'update']);
        Route::delete('/shorts/{uuid}', [AdminShortsController::class, 'destroy']);
        Route::post('/shorts/{uuid}/restore', [AdminShortsController::class, 'restore']);
        Route::patch('/shorts/{uuid}/activate', [AdminShortsController::class, 'activate']);
        Route::patch('/shorts/{uuid}/deactivate', [AdminShortsController::class, 'deactivate']);
        Route::post('/shorts/{uuid}/video', [AdminShortsController::class, 'uploadVideo']);
        Route::post('/shorts/{uuid}/thumbnail', [AdminShortsController::class, 'uploadThumbnail']);
    });

    // ── Gestão de usuários ───────────────────────────────────────────────────
    // Listagem/show acessível por qualquer admin; ban, role e convite requerem super_admin.
    Route::get('/users', [AdminUserController::class, 'index']);
    Route::get('/users/admins', [AdminUserController::class, 'admins']);
    Route::get('/users/invitations', [AdminUserController::class, 'invitations'])->middleware('admin:super_admin');
    Route::get('/users/{uuid}', [AdminUserController::class, 'show']);

    Route::middleware('admin:super_admin')->group(function () {
        Route::post('/canais', [AdminCanalController::class, 'store']);
        Route::patch('/canais/{canalUuid}/featured', [AdminCanalController::class, 'updateFeatured']);
        Route::patch('/users/{uuid}/ban', [AdminUserController::class, 'ban']);
        Route::patch('/users/{uuid}/unban', [AdminUserController::class, 'unban']);
        Route::post('/users/{uuid}/reset-password', [AdminUserController::class, 'resetPassword']);
        Route::patch('/users/{uuid}/role', [AdminUserController::class, 'updateRole']);
        Route::delete('/users/{uuid}/role', [AdminUserController::class, 'removeAdminRole']);
        Route::post('/users/invite', [AdminUserController::class, 'invite']);
    });
});

// Confirma suporte antes de o app expor um link público de VOD.
Route::get('/share/content/{uuid}', [ContentShareController::class, 'link'])
    ->middleware('throttle:resolve.content');
