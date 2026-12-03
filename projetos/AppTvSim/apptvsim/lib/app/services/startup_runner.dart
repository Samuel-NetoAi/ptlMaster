import 'dart:async';
import 'package:flutter/foundation.dart';
import 'failure_diagnostics.dart';

enum StartupStage {
  api,
  personalData,
  devSession,
  channel,
  migrations,
  orientation,
  links,
  cast,
  progressSync,
  offlineDownloads,
}

/// Apenas a etapa é carregada para a interface; nunca o erro do plugin/token.
class StartupFailure implements Exception {
  const StartupFailure(this.stage);
  final StartupStage stage;
}

class StartupRunner {
  const StartupRunner({this.optionalTimeout = const Duration(seconds: 3)});
  final Duration optionalTimeout;

  Future<void> requiredStep(
    StartupStage stage,
    FutureOr<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      FailureDiagnostics.instance.record(
        FailureArea.startup,
        FailureOperation.values.byName(stage.name),
        error,
      );
      throw StartupFailure(stage);
    }
  }

  Future<void> optionalStep(
    StartupStage stage,
    FutureOr<void> Function() action,
  ) async {
    try {
      await Future<void>.sync(action).timeout(optionalTimeout);
    } catch (error) {
      FailureDiagnostics.instance.record(
        FailureArea.startup,
        FailureOperation.values.byName(stage.name),
        error,
      );
      // Não imprimir exceção/stack: podem conter URLs, tokens e dados pessoais.
      debugPrint('TVSIM_STARTUP optional_failed stage=${stage.name}');
    }
  }
}
