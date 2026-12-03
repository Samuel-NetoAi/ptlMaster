import 'package:flutter/material.dart';

import '../data/auth_repository.dart';

/// Roda uma ação de autenticação (login, cadastro, envio/redefinição de
/// senha) tratando erro de forma padronizada: [AuthException] mostra a
/// mensagem do backend, qualquer outra exceção cai no [genericError] — e
/// [onDone] sempre roda ao final (tipicamente para desligar o loading).
mixin AuthActionRunner<T extends StatefulWidget> on State<T> {
  void setAuthError(String? message);

  Future<void> runAuthAction(
    Future<void> Function() action, {
    required VoidCallback onDone,
    String genericError = 'Erro inesperado. Tente novamente.',
  }) async {
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setAuthError(e.message);
    } catch (_) {
      if (mounted) setAuthError(genericError);
    } finally {
      if (mounted) onDone();
    }
  }
}
