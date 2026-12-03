import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/launcher_profile_store.dart';
import '../../features/canais/data/canal_store.dart';
import '../../features/canais/domain/canal.dart';
import '../../features/home/presentation/pages/main_shell_page.dart';
import '../../features/auth/presentation/pages/welcome_page.dart';
import '../../features/shorts/presentation/pages/short_detail_page.dart';
import '../../features/home/presentation/pages/content_detail_page.dart';
import 'pending_deep_link.dart';
import '../channel_availability.dart';

/// Conta autenticada ainda sem nome salvo (primeiro login/cadastro nela).
/// Cadastro já salva o nome digitado no formulário antes de chegar aqui, então
/// só quem loga (sem passar pelo cadastro) numa conta nova cai nesse caso.
Future<bool> authenticatedAccountNeedsFirstAccess() async {
  final name = await LauncherProfileStore.instance.getDisplayName(
    authenticated: true,
  );
  return name == null;
}

/// Pra onde mandar uma conta autenticada, verificado nesta ordem: nome ainda
/// não capturado > canal já selecionado > grid de canais. Compartilhado por
/// [navigateAfterAuth] (login/cadastro) e pelo branch autenticado do
/// [SplashPage] (`splash_page.dart`) — mesmas regras nos dois lugares.
enum AuthenticatedLaunchTarget {
  /// Nome ainda não capturado — abre o launcher direto no primeiro acesso,
  /// independente de já ter canal selecionado (nome é por conta, não por
  /// canal).
  firstAccess,

  /// Nome já capturado e um canal já selecionado (de uma sessão anterior ou
  /// de ter acabado de escolher no grid) — pula o grid, entra direto no
  /// shell desse canal. "Canais como objetos": todo canal segue este único
  /// caminho, sem caso especial por slug.
  mainShell,

  /// Nome já capturado, mas ainda sem canal — mostra o grid pra escolher.
  canalGrid,
}

/// [canal] só é não-nulo quando [target] é [AuthenticatedLaunchTarget.mainShell].
typedef AuthenticatedLaunchResolution = ({
  AuthenticatedLaunchTarget target,
  Canal? canal,
});

Future<AuthenticatedLaunchResolution> resolveAuthenticatedLaunchTarget() async {
  if (!ChannelAvailability.partnerSelectionEnabled) {
    return (
      target: AuthenticatedLaunchTarget.mainShell,
      canal: CanalStore.instance.current,
    );
  }
  if (await authenticatedAccountNeedsFirstAccess()) {
    return (target: AuthenticatedLaunchTarget.firstAccess, canal: null);
  }

  final canal = CanalStore.instance.current;
  if (canal == null) {
    return (target: AuthenticatedLaunchTarget.canalGrid, canal: null);
  }

  return (target: AuthenticatedLaunchTarget.mainShell, canal: canal);
}

/// Após login/cadastro, abre a central de parceiros. Links diretos para shorts
/// continuam indo imediatamente ao conteúdo solicitado.
///
/// Resolve aqui — antes de navegar — se a conta ainda precisa do primeiro
/// acesso (nome), pra o launcher já abrir direto nisso, sem nenhum frame
/// chamando quem acabou de autenticar de "Visitante"; e se o canal já foi
/// escolhido (normalmente sim — o usuário só chega ao login depois de tocar
/// num canal no grid), pula direto pro app.
Future<void> navigateAfterAuth(BuildContext context) async {
  final pendingShortId = PendingDeepLink.shortId;
  final pendingContentId = PendingDeepLink.contentId;
  PendingDeepLink.clear();

  if (pendingShortId == null && pendingContentId == null) {
    final resolution = await resolveAuthenticatedLaunchTarget();
    if (!context.mounted) return;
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

  context.go(MainShellPage.routeName);
  context.push(
    pendingContentId != null
        ? '${ContentDetailPage.routeName}/${Uri.encodeComponent(pendingContentId)}'
        : '${ShortDetailPage.routeName}/${Uri.encodeComponent(pendingShortId!)}',
  );
}
