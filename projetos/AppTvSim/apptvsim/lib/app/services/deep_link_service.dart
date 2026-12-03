import '../channel_availability.dart';
import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';

import '../../features/canais/data/canais_repository.dart';
import '../../features/canais/data/canal_store.dart';
import 'shared_content_link.dart';
import 'session_service.dart';
import 'failure_diagnostics.dart';
import '../router/app_router.dart';
import 'pending_deep_link.dart';
import '../../features/auth/data/google_browser_auth.dart';
import '../../features/auth/presentation/pages/google_browser_login_page.dart';

/// Escuta App Links (Android) / Universal Links (iOS) do link de "Enviar"
/// de shorts e VOD. Shorts mantêm os dois formatos: o antigo, sem canal
/// (`https://{host}/shorts/{id}`, sempre funciona) e o novo, com o slug do
/// canal no path (`https://{host}/c/{slug}/shorts/{id}`).
/// VOD usa `/c/{slug}/content/{id}` e abre os detalhes do programa/filme.
///
/// Nunca navega direto se o usuário ainda não estiver autenticado — o
/// `redirect` do router (`app_router.dart`) já manda pra Welcome/Login
/// sozinho; nesse caso só guarda em [PendingDeepLink] pra
/// `postAuthNavigation` retomar depois do login/cadastro.
class DeepLinkService {
  DeepLinkService._();

  static final _appLinks = AppLinks();
  static StreamSubscription<Uri>? _subscription;
  static int _linkRevision = 0;

  /// Chamado uma vez no `main.dart`, antes do `runApp` — resolve o link de
  /// cold start (se houver) e assina os links recebidos com o app já vivo
  /// (o que `singleTop`/`onNewIntent` produz no Android).
  static Future<void> init() async {
    _subscription ??= _appLinks.uriLinkStream.listen(
      _handleUriFireAndForget,
      onError: (Object error) => FailureDiagnostics.instance.record(
        FailureArea.deepLink,
        FailureOperation.resolveLink,
        error,
      ),
    );
    final initialUri = await _appLinks.getInitialLink().timeout(
      const Duration(seconds: 2),
    );
    if (initialUri != null) {
      await _handleUri(initialUri);
    }
  }

  static void _handleUriFireAndForget(Uri uri) {
    unawaited(
      _handleUri(uri).catchError((Object error) {
        FailureDiagnostics.instance.record(
          FailureArea.deepLink,
          FailureOperation.resolveLink,
          error,
        );
      }),
    );
  }

  static Future<void> _handleUri(Uri uri) async {
    if (GoogleBrowserAuth.isReturnLink(uri)) {
      GoogleBrowserAuth.returnRequested = true;
      if (!AppRouter.authNotifier.isLoading &&
          !AppRouter.authNotifier.isAuthenticated) {
        resumeGoogleLogin(AppRouter.router);
      }
      return;
    }
    final link = SharedContentLink.parse(uri);
    if (link == null) return;
    final revision = ++_linkRevision;
    final sessionRevision = SessionService.instance.revision;
    final resolved = await CanaisRepository.instance.resolveContent(link.id);
    if (resolved == null ||
        revision != _linkRevision ||
        !SessionService.instance.isCurrent(sessionRevision) ||
        (link.isShort
            ? resolved.type != 'short'
            : !['movie', 'series'].contains(resolved.type)) ||
        (link.canalSlug != null && link.canalSlug != resolved.canal.slug) ||
        !ChannelAvailability.allows(resolved.canal.slug)) {
      return;
    }
    await CanalStore.instance.select(resolved.canal);
    if (revision != _linkRevision ||
        !SessionService.instance.isCurrent(sessionRevision)) {
      return;
    }
    PendingDeepLink.clear();
    if (!AppRouter.authNotifier.isLoading &&
        AppRouter.authNotifier.isAuthenticated) {
      AppRouter.router.push(link.route);
    } else if (link.isShort) {
      PendingDeepLink.shortId = link.id;
    } else {
      PendingDeepLink.contentId = link.id;
    }
  }

  /// Retoma a tela existente, inclusive quando ela foi aberta com push.
  /// A URI do navegador pode continuar apontando para a página abaixo dela.
  static void resumeGoogleLogin(GoRouter router) {
    if (router.routerDelegate.currentConfiguration.isNotEmpty &&
        router.state.matchedLocation == GoogleBrowserLoginPage.routeName) {
      return;
    }
    router.go(GoogleBrowserLoginPage.routeName);
  }
}
