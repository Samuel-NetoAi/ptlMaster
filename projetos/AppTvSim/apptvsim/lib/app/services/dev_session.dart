import 'package:flutter/foundation.dart' show kDebugMode;

import '../network/api_config.dart';
import 'auth_storage.dart';

/// Sessão de desenvolvimento: abre o app direto na home contra a API local,
/// onde o login Google não funciona (as credenciais OAuth só existem em
/// produção).
///
/// Só tem efeito quando os três valem ao mesmo tempo: build de debug, API
/// não-produção (`API_BASE_URL` apontando pra outro host) e
/// `DEV_ACCESS_TOKEN` definido. Os tokens são gerados no banco LOCAL por
/// `scripts/gerar-sessao-dev.sh` e passados por `--dart-define-from-file`;
/// em release ou contra produção esta classe não faz nada.
class DevSession {
  DevSession._();

  static const _accessToken = String.fromEnvironment('DEV_ACCESS_TOKEN');
  static const _refreshToken = String.fromEnvironment('DEV_REFRESH_TOKEN');
  static const _isAdmin = bool.fromEnvironment('DEV_IS_ADMIN');

  static bool get isActive =>
      kDebugMode && ApiConfig.isNonProductionApi && _accessToken.isNotEmpty;

  static Future<void> applyIfConfigured() async {
    if (!isActive) return;
    await AuthStorage.instance.saveTokens(
      accessToken: _accessToken,
      refreshToken: _refreshToken.isEmpty ? _accessToken : _refreshToken,
      expiresIn: const Duration(days: 30).inSeconds,
      isAdmin: _isAdmin,
    );
  }
}
