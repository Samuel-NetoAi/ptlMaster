import 'package:flutter/foundation.dart';

import '../../features/auth/data/launcher_profile_store.dart';
import '../../features/canais/data/canal_store.dart';
import '../router/app_router.dart';
import 'auth_storage.dart';
import 'active_account_profile.dart';
import 'offline/offline_downloads.dart';
import 'pending_deep_link.dart';
import 'personal_data_storage.dart';
import 'saved_accounts.dart';

/// Encerramento local compartilhado por logout, rejeição de sessão e exclusão.
/// Não chama a API: evita renovar a sessão durante a própria saída.
class SessionService extends ChangeNotifier {
  SessionService._();
  static final instance = SessionService._();

  Future<void>? _ending;
  bool _isEnding = false;
  int _revision = 0;
  bool get isEnding => _isEnding;
  int get revision => _revision;
  bool isCurrent(int revision) => !_isEnding && revision == _revision;

  Future<void> endSession({bool deleteAccountData = false}) =>
      _ending ??= _clear(deleteAccountData).whenComplete(() => _ending = null);

  /// Troca a conta ativa sem passar pela tela de login: encerra os dados da
  /// sessão atual (como no logout, sem chamar a API) e [install] grava a
  /// sessão da outra conta. Requisições da conta anterior ficam obsoletas
  /// pela revisão nova. Se [install] falhar, o app fica sem sessão.
  Future<void> replaceSession(Future<void> Function() install) async {
    final pending = _ending;
    if (pending != null) await pending;
    _isEnding = true;
    _revision++;
    notifyListeners();
    PendingDeepLink.clear();
    var installed = false;
    try {
      await PersonalDataStorage.instance.discardUnscopedLegacy();
      await Future.wait([
        LauncherProfileStore.instance.endAuthenticatedSession(),
        AuthStorage.instance.clear(),
      ]);
      await CanalStore.instance.clear();
      await install();
      installed = true;
    } finally {
      _isEnding = false;
      if (!installed) {
        await AuthStorage.instance.clear();
        AppRouter.authNotifier.setAuthenticated(false);
      }
      notifyListeners();
    }
  }

  /// Changes consumption identity without changing authentication tokens.
  Future<void> changeProfile(Future<void> Function() install) async {
    if (_isEnding) throw StateError('Aguarde a troca atual.');
    _isEnding = true;
    _revision++;
    notifyListeners();
    PendingDeepLink.clear();
    try {
      await install();
    } finally {
      _isEnding = false;
      notifyListeners();
    }
  }

  Future<void> _clear(bool deleteAccountData) async {
    _isEnding = true;
    _revision++;
    notifyListeners();
    PendingDeepLink.clear();
    try {
      try {
        if (deleteAccountData) {
          final key = await SavedAccounts.currentKey();
          if (key != null) await SavedAccounts.instance.forget(key);
          // Arquivos antes dos registros: o escopo da conta ainda é legível.
          try {
            await OfflineDownloads.instance.deleteCurrentAccountFiles();
          } catch (_) {}
          await PersonalDataStorage.instance.deleteCurrentAccount();
          await ActiveAccountProfile.forgetCurrentAccount();
          await LauncherProfileStore.instance.deleteCurrentAccountProfile();
        }
        await PersonalDataStorage.instance.discardUnscopedLegacy();
      } finally {
        await Future.wait([
          LauncherProfileStore.instance.endAuthenticatedSession(),
          AuthStorage.instance.clear(),
        ]);
      }
    } finally {
      try {
        await CanalStore.instance.clear();
      } finally {
        AppRouter.authNotifier.setAuthenticated(false);
        _isEnding = false;
        notifyListeners();
      }
    }
  }
}
