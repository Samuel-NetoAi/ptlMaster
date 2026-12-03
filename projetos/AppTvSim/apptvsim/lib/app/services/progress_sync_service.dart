import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../features/canais/data/canal_store.dart';
import '../../features/player/data/player_repository.dart';
import '../router/app_router.dart';
import 'failure_diagnostics.dart';

/// Retenta enquanto o app está ativo, sem depender do tipo de rede reportado.
/// A API pode voltar mesmo quando Wi-Fi/dados móveis não mudam de estado.
class ProgressSyncService with WidgetsBindingObserver {
  ProgressSyncService({
    Future<void> Function()? synchronize,
    this.retryInterval = const Duration(seconds: 30),
  }) : _synchronize =
           synchronize ?? PlayerRepository.instance.syncPendingProgress;

  final Future<void> Function() _synchronize;
  final Duration retryInterval;
  Timer? _timer;
  bool _started = false;
  bool _active = true;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    AppRouter.authNotifier.addListener(_trigger);
    CanalStore.instance.addListener(_trigger);
    final state = WidgetsBinding.instance.lifecycleState;
    _active = state == null || state == AppLifecycleState.resumed;
    if (_active) _resume();
  }

  void _resume() {
    _timer?.cancel();
    _trigger();
    _timer = Timer.periodic(retryInterval, (_) => _trigger());
  }

  void _trigger() {
    if (!_started || !_active) return;
    unawaited(
      _synchronize().catchError((Object error) {
        FailureDiagnostics.instance.record(
          FailureArea.progressSync,
          FailureOperation.progressSync,
          error,
        );
      }),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_active && _started) _resume();
  }

  void dispose() {
    _started = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AppRouter.authNotifier.removeListener(_trigger);
    CanalStore.instance.removeListener(_trigger);
  }
}
