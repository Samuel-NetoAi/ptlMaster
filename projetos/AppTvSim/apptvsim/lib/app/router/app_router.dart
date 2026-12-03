import '../channel_availability.dart';
import '../../features/canais/data/canal_store.dart';
import '../../features/canais/data/canais_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/google_browser_login_page.dart';
import '../../features/auth/data/google_browser_auth.dart';
import '../../features/auth/presentation/pages/register_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/auth/presentation/pages/welcome_page.dart';
import '../../features/account/presentation/pages/account_settings_page.dart';
import '../../features/account/presentation/pages/profile_settings_pages.dart';
import '../../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../features/canais/domain/canal.dart';
import '../../features/communities/presentation/pages/communities_hub_page.dart';
import '../../features/communities/presentation/pages/community_detail_page.dart';
import '../../features/dtv/presentation/pages/dtv_coming_soon_page.dart';
import '../../features/home/presentation/pages/content_detail_page.dart';
import '../../features/home/presentation/pages/main_shell_page.dart';
import '../../features/home/presentation/pages/search_page.dart';
import '../../features/legal/presentation/pages/privacy_policy_page.dart';
import '../../features/legal/presentation/pages/terms_of_use_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/onboarding/presentation/pages/splash_page.dart';
import '../../features/player/presentation/pages/player_page.dart';
import '../../features/shorts/presentation/pages/short_detail_page.dart';
import '../../features/account/presentation/widgets/creator_profile_section.dart';
import '../services/auth_notifier.dart';
import '../services/auth_storage.dart';

class AppRouter {
  AppRouter._();

  static final authNotifier = AuthNotifier();

  static final router = GoRouter(
    initialLocation: SplashPage.routeName,
    refreshListenable: authNotifier,
    redirect: (context, state) async {
      final loc = state.matchedLocation;

      // Uma URL completa (https://...) nunca é uma rota interna válida —
      // acontece quando o Android encaminha o Intent do App Link direto
      // pro canal de navegação do Flutter Engine, por cima do que o
      // app_links/DeepLinkService já trata (esse sim resolve o canal e
      // navega certo). Sem isso, o GoRouter mostra "Page Not Found" por
      // cima da navegação real.
      if (!loc.startsWith('/')) {
        return authNotifier.isAuthenticated
            ? MainShellPage.routeName
            : WelcomePage.routeName;
      }

      if (authNotifier.isLoading) {
        return loc == SplashPage.routeName ? null : SplashPage.routeName;
      }

      if (!authNotifier.hasSeenOnboarding) {
        return loc == OnboardingPage.routeName
            ? null
            : OnboardingPage.routeName;
      }

      if (!authNotifier.isAuthenticated &&
          loc != GoogleBrowserLoginPage.routeName &&
          (loc == WelcomePage.routeName ||
              loc == LoginPage.routeName ||
              GoogleBrowserAuth.returnRequested)) {
        final pending = await GoogleBrowserAuth.instance.store.read();
        GoogleBrowserAuth.returnRequested = false;
        if (pending != null) return GoogleBrowserLoginPage.routeName;
      }

      // Temporariamente a entrada é exclusiva da TV Sim Brasil. A rota do
      // launcher fica preservada, mas indisponível inclusive por URL/histórico.
      if (!ChannelAvailability.partnerSelectionEnabled) {
        if (loc == WelcomePage.routeName) {
          return authNotifier.isAuthenticated
              ? MainShellPage.routeName
              : LoginPage.routeName;
        }
      }

      // Documentos legais são acessíveis de qualquer lugar (autenticado ou
      // não — linkados tanto do Login/Cadastro quanto, futuramente, da
      // Conta), então ficam fora do jogo de redirect de telas públicas.
      final isLegal =
          loc == TermsOfUsePage.routeName || loc == PrivacyPolicyPage.routeName;
      if (isLegal) return null;

      // state.extra não sobrevive a reload de página (web) nem a
      // restauração de estado — sem o e-mail, a tela não tem como
      // funcionar (reenviar código/redefinir senha dependem dele). Volta
      // pro Login em vez de derrubar o app com um cast nulo.
      if (loc == ResetPasswordPage.routeName && state.extra is! String) {
        return LoginPage.routeName;
      }

      final authenticationRedirect = authenticationRedirectFor(
        isAuthenticated: authNotifier.isAuthenticated,
        location: loc,
      );
      if (authenticationRedirect != null) return authenticationRedirect;

      // Só resolve o contexto de conteúdo após os guards. Logout/login e
      // documentos públicos não devem aguardar uma chamada de rede de canal.
      if (!ChannelAvailability.partnerSelectionEnabled &&
          authNotifier.isAuthenticated &&
          CanalStore.instance.current == null) {
        final primary = await CanaisRepository.instance.getCanal(
          ChannelAvailability.primarySlug,
        );
        if (primary != null) await CanalStore.instance.select(primary);
      }

      // Guard de UX, não de segurança — o backend já recusa não-admins com
      // 403 independente disso. Lido fresco a cada navegação (não cacheado
      // no AuthNotifier) pra nunca ficar obsoleto entre login/logout.
      if (loc == AdminDashboardPage.routeName &&
          !await AuthStorage.instance.isAdmin()) {
        return MainShellPage.routeName;
      }

      return null;
    },
    routes: [
      // Splash → Onboarding → primeiro acesso → launcher → autenticação.
      // O launcher também dá acesso público à demonstração de parceiros.
      GoRoute(
        path: SplashPage.routeName,
        pageBuilder: (_, state) =>
            _fadePage(state: state, child: const SplashPage()),
      ),
      GoRoute(
        path: OnboardingPage.routeName,
        pageBuilder: (_, state) =>
            _fadePage(state: state, child: const OnboardingPage()),
      ),
      GoRoute(
        path: WelcomePage.routeName,
        pageBuilder: (_, state) => _fadePage(
          state: state,
          child: WelcomePage(knownFirstAccess: state.extra == true),
        ),
      ),
      GoRoute(
        path: GoogleBrowserLoginPage.routeName,
        builder: (_, _) => const GoogleBrowserLoginPage(),
      ),
      GoRoute(
        path: LoginPage.routeName,
        pageBuilder: (_, state) =>
            _fadePage(state: state, child: const LoginPage()),
      ),
      GoRoute(
        path: RegisterPage.routeName,
        pageBuilder: (_, state) =>
            _fadePage(state: state, child: const RegisterPage()),
      ),
      GoRoute(
        path: ResetPasswordPage.routeName,
        pageBuilder: (_, state) => _fadePage(
          state: state,
          child: ResetPasswordPage(email: state.extra as String),
        ),
      ),
      GoRoute(
        path: MainShellPage.routeName,
        builder: (_, state) => MainShellPage(
          canal: state.extra is Canal ? state.extra as Canal : null,
        ),
      ),
      // A rota direta também abre a busca dentro do shell para preservar a
      // barra inferior e o mesmo comportamento dos atalhos da Home/Explorar.
      GoRoute(
        path: SearchPage.routeName,
        builder: (_, state) {
          return MainShellPage(
            openSearchInitially: true,
            initialSearchQuery: state.uri.queryParameters['q'],
          );
        },
      ),
      // Biblioteca continua sendo somente uma aba do MainShellPage.
      GoRoute(
        path: AccountSettingsPage.routeName,
        builder: (_, _) => const AccountSettingsPage(),
      ),
      // Configurações do Perfil: cada opção do menu é uma página própria.
      GoRoute(
        path: ProfileSettingsPage.routeName,
        builder: (_, _) => const ProfileSettingsPage(),
      ),
      GoRoute(
        path: ManageProfilesPage.routeName,
        builder: (_, _) => const ManageProfilesPage(),
      ),
      GoRoute(
        path: MyAccountPage.routeName,
        builder: (_, _) => const MyAccountPage(),
      ),
      GoRoute(
        path: AppPreferencesPage.routeName,
        builder: (_, _) => const AppPreferencesPage(),
      ),
      GoRoute(
        path: DownloadsSettingsPage.routeName,
        builder: (_, _) => const DownloadsSettingsPage(),
      ),
      GoRoute(path: AboutPage.routeName, builder: (_, _) => const AboutPage()),
      GoRoute(
        path: DtvComingSoonPage.routeName,
        builder: (_, _) => const DtvComingSoonPage(),
      ),
      GoRoute(
        path: AdminDashboardPage.routeName,
        builder: (_, _) => const AdminDashboardPage(),
      ),
      GoRoute(
        path: TermsOfUsePage.routeName,
        builder: (_, _) => const TermsOfUsePage(),
      ),
      GoRoute(
        path: PrivacyPolicyPage.routeName,
        builder: (_, _) => const PrivacyPolicyPage(),
      ),
      GoRoute(
        path: '${ContentDetailPage.routeName}/:id',
        builder: (_, state) =>
            ContentDetailPage(contentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '${PlayerPage.routeName}/:contentId',
        builder: (_, state) => PlayerPage(
          contentId: state.pathParameters['contentId']!,
          episodeId: state.uri.queryParameters['episodeId'],
          routeArgs: state.extra as PlayerRouteArgs?,
        ),
      ),
      // Short avulso, aberto por link de compartilhar/App Link/Universal
      // Link (ver DeepLinkService) — de propósito fora da lista `isPublic`
      // acima, então usuário deslogado é mandado pra WelcomePage como o
      // resto do app (o backend não mostra nada pra quem não tem token
      // mesmo).
      GoRoute(
        path: '${ShortDetailPage.routeName}/:id',
        builder: (_, state) =>
            ShortDetailPage(shortId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '${CreatorProfilePage.routeName}/:id',
        builder: (_, state) =>
            CreatorProfilePage(userId: state.pathParameters['id']!),
      ),
      // O hub de Comunidades não tem mais rota própria — vive como aba
      // oculta do MainShellPage (mesmo padrão de Linha), alcançável só pelo
      // ExploreSectionHeader compartilhado. Só o detalhe de uma comunidade
      // continua sendo uma rota empurrada de verdade.
      GoRoute(
        path: '${CommunitiesHubPage.routeName}/:id',
        builder: (_, state) =>
            CommunityDetailPage(communityId: state.pathParameters['id']!),
      ),
    ],
  );
}

/// Separa o launcher e as telas de Login/Cadastro do resto do app. Login é
/// exigido antes de qualquer canal — TV Sim Brasil ou parceiro, sem exceção.
String? authenticationRedirectFor({
  required bool isAuthenticated,
  required String location,
}) {
  final entryRoute = ChannelAvailability.partnerSelectionEnabled
      ? WelcomePage.routeName
      : LoginPage.routeName;
  if (!ChannelAvailability.partnerSelectionEnabled &&
      location == WelcomePage.routeName) {
    return isAuthenticated ? MainShellPage.routeName : LoginPage.routeName;
  }
  final isLauncherSurface = location == WelcomePage.routeName;
  final isAuthenticationSurface =
      location == GoogleBrowserLoginPage.routeName ||
      location == LoginPage.routeName ||
      location == RegisterPage.routeName ||
      location == ResetPasswordPage.routeName;
  final isPublic = isLauncherSurface || isAuthenticationSurface;

  if (!isAuthenticated && !isPublic) return entryRoute;
  if (isAuthenticated && isAuthenticationSurface) {
    return ChannelAvailability.partnerSelectionEnabled
        ? WelcomePage.routeName
        : MainShellPage.routeName;
  }
  return null;
}

/// Fade in/out no lugar do slide padrão da plataforma — usado só nas telas
/// públicas de entrada (Splash/Onboarding/Welcome/Login/Cadastro/Reset).
CustomTransitionPage<void> _fadePage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}
