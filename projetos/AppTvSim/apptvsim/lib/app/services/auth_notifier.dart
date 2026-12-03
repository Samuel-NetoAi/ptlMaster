import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_storage.dart';
import 'failure_diagnostics.dart';

class AuthNotifier extends ChangeNotifier {
  AuthNotifier() {
    _init();
  }

  static const _onboardingKey = 'has_seen_onboarding';

  bool _isAuthenticated = false;
  bool _isLoading = true;
  bool _hasSeenOnboarding = false;

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  bool get hasSeenOnboarding => _hasSeenOnboarding;

  Future<void> _init() async {
    try {
      // Both calls use SharedPreferences only — no SecureStorage at startup.
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
      _hasSeenOnboarding = prefs.getBool(_onboardingKey) ?? false;

      final hasToken = await AuthStorage.instance.hasToken().timeout(
        const Duration(seconds: 3),
      );
      // Access token expirado pode ser renovado pelo refresh token. A API
      // decide se a sessão foi revogada; o relógio local não exige novo login.
      // Sem rede, mantém a sessão para tentar renovar na próxima requisição.
      _isAuthenticated = hasToken;
    } catch (error) {
      FailureDiagnostics.instance.record(
        FailureArea.authentication,
        FailureOperation.loadSession,
        error,
      );
      // Erros de armazenamento podem incluir dados privados; registrar só a etapa.
      debugPrint('TVSIM_STARTUP auth_state_failed');
      _isAuthenticated = false;
      _hasSeenOnboarding = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setAuthenticated(bool value) {
    if (_isAuthenticated == value) return;
    _isAuthenticated = value;
    notifyListeners();
  }

  Future<void> markOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, true);
    _hasSeenOnboarding = true;
    notifyListeners();
  }
}
