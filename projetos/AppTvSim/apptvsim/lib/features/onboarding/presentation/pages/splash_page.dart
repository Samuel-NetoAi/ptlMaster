import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../../app/router/app_router.dart';
import '../../../../app/services/pending_deep_link.dart';
import '../../../../app/services/post_auth_navigation.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../auth/presentation/pages/welcome_page.dart';
import '../../../canais/data/canal_store.dart';
import '../../../canais/domain/canal.dart';
import '../../../home/presentation/pages/main_shell_page.dart';
import 'onboarding_page.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  static const routeName = '/splash';

  /// Mantém todos os elementos da arte 16:9 visíveis também em celulares
  /// verticais. `cover` preenchia a tela pela altura, ampliando o logo e
  /// cortando as laterais do vídeo.
  static const videoFit = BoxFit.contain;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  static const _videoAsset = 'assets/videos/splash_screen_art_4.mp4';

  VideoPlayerController? _videoController;
  bool _videoFinished = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    AppRouter.authNotifier.addListener(_maybeNavigate);
    _initVideo();
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.asset(_videoAsset);
    _videoController = controller;
    controller.addListener(_handleVideoUpdate);

    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.play();
      setState(() {});
    } catch (_) {
      // Sem vídeo (asset ausente/falha de decodificação): segue pro fluxo
      // normal de navegação em vez de travar a abertura do app nele.
      _videoFinished = true;
      _maybeNavigate();
    }
  }

  void _handleVideoUpdate() {
    if (_videoFinished) return;
    final value = _videoController?.value;
    if (value == null) return;

    final duration = value.duration;
    final finished =
        value.hasError ||
        (duration > Duration.zero && value.position >= duration);
    if (!finished) return;

    _videoFinished = true;
    _maybeNavigate();
  }

  Future<void> _maybeNavigate() async {
    if (!mounted || _navigated || !_videoFinished) return;

    final auth = AppRouter.authNotifier;
    if (auth.isLoading) return;

    // Links diretos continuam levando o usuário autenticado ao conteúdo.
    // Na abertura comum, o primeiro acesso coleta o nome antes de revelar o
    // launcher de parceiros.
    if (auth.hasSeenOnboarding &&
        auth.isAuthenticated &&
        PendingDeepLink.hasPending) {
      _navigated = true;
      await navigateAfterAuth(context);
      return;
    }

    if (!auth.hasSeenOnboarding) {
      if (GoRouterState.of(context).matchedLocation ==
          OnboardingPage.routeName) {
        return;
      }
      _navigated = true;
      context.go(OnboardingPage.routeName);
      return;
    }

    if (GoRouterState.of(context).matchedLocation == WelcomePage.routeName) {
      return;
    }

    if (auth.isAuthenticated) {
      // Resolve aqui — antes de navegar — nome ainda não capturado (nunca
      // abre o launcher como "Visitante" pra quem já autenticou) e canal já
      // selecionado (sessão anterior: pula o grid, entra direto — no shell
      // certo pro canal, TV Sim ou parceiro).
      final resolution = await resolveAuthenticatedLaunchTarget();
      if (!mounted || _navigated) return;
      _navigated = true;
      switch (resolution.target) {
        case AuthenticatedLaunchTarget.firstAccess:
          context.go(WelcomePage.routeName, extra: true);
        case AuthenticatedLaunchTarget.mainShell:
          context.go(MainShellPage.routeName, extra: resolution.canal);
        case AuthenticatedLaunchTarget.canalGrid:
          context.go(WelcomePage.routeName, extra: false);
      }
      return;
    }

    // Visitante com canal persistido de uma sessão anterior: retoma o login
    // direto nesse canal, sem passar pelo grid de novo.
    _navigated = true;
    context.go(guestLaunchRouteFor(CanalStore.instance.current));
  }

  @override
  void dispose() {
    AppRouter.authNotifier.removeListener(_maybeNavigate);
    _videoController?.removeListener(_handleVideoUpdate);
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = _videoController;
    final videoReady = controller != null && controller.value.isInitialized;

    return Scaffold(
      // A arte tem fundo preto; as faixas do vídeo 16:9 no celular devem
      // manter essa cor, independentemente do tema do canal persistido.
      backgroundColor: Colors.black,
      body: videoReady
          ? SizedBox.expand(
              child: FittedBox(
                fit: SplashPage.videoFit,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
            )
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/branding/tvsim_logo_splash_screen.png',
                    width: 254,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation(
                        theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Decisão pura pro cold start / retomada de um visitante: com canal
/// persistido de uma sessão anterior, retoma o login direto nesse canal; sem
/// canal salvo, volta pro grid pra escolher um primeiro.
String guestLaunchRouteFor(Canal? canal) {
  return canal == null ? WelcomePage.routeName : LoginPage.routeName;
}
