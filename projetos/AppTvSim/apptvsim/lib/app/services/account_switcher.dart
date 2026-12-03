import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../features/auth/data/launcher_profile_store.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/home/presentation/pages/main_shell_page.dart';
import '../network/api_config.dart';
import '../router/app_router.dart';
import 'auth_storage.dart';
import 'saved_accounts.dart';
import 'session_service.dart';

/// Resultado de uma troca de conta.
enum AccountSwitchResult { switched, needsLogin, failed }

/// Várias contas no mesmo aparelho (opção A): trocar, adicionar e remover.
/// Não depende do backend além dos endpoints de autenticação existentes.
abstract final class AccountSwitcher {
  /// Mensagem exibida sobre o app enquanto a troca acontece.
  static final busy = ValueNotifier<String?>(null);

  /// Torna [target] a conta ativa. Sem sessão guardada (expirou ou foi
  /// encerrada), devolve [AccountSwitchResult.needsLogin].
  static Future<AccountSwitchResult> switchTo(SavedAccount target) async {
    if (busy.value != null) return AccountSwitchResult.failed;
    final saved = SavedAccounts.instance;
    if (await SavedAccounts.currentKey() == target.key) {
      return AccountSwitchResult.switched;
    }
    if (!await saved.hasParkedSession(target.key)) {
      return AccountSwitchResult.needsLogin;
    }
    busy.value = 'Entrando como ${target.displayName}…';
    try {
      // Guarda a conta atual antes de sair dela.
      await saved.parkCurrent();
      final session = await saved.takeParkedSession(target.key);
      if (session == null) return AccountSwitchResult.needsLogin;
      await SessionService.instance.replaceSession(() async {
        await AuthStorage.instance.restoreSession(session);
        await LauncherProfileStore.instance.beginAuthenticatedSession(
          target.email,
        );
      });
      await saved.rememberCurrent();
      AppRouter.authNotifier.setAuthenticated(true);
      AppRouter.router.go(MainShellPage.routeName);
      return AccountSwitchResult.switched;
    } catch (_) {
      AppRouter.router.go(LoginPage.routeName);
      return AccountSwitchResult.failed;
    } finally {
      busy.value = null;
    }
  }

  /// "+": guarda a conta atual e abre o login para entrar em outra.
  static Future<void> addAccount() async {
    if (busy.value != null) return;
    busy.value = 'Abrindo login…';
    try {
      await SavedAccounts.instance.parkCurrent();
      await SessionService.instance.endSession();
      AppRouter.router.go(LoginPage.routeName);
    } finally {
      busy.value = null;
    }
  }

  /// Remove outra conta deste aparelho, encerrando a sessão dela no servidor
  /// quando possível (melhor esforço; sem rede, só some daqui).
  static Future<void> removeFromDevice(SavedAccount account) async {
    final session = await SavedAccounts.instance.peekParkedSession(account.key);
    await SavedAccounts.instance.forget(account.key);
    final token = session?['access_token'];
    if (token == null) return;
    try {
      await Dio(
        BaseOptions(
          baseUrl: ApiConfig.activeBaseUrl,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      ).post<void>('/auth/logout');
    } catch (_) {}
  }
}
