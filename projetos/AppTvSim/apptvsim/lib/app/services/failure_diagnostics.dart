import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum FailureArea {
  startup,
  authentication,
  framework,
  asynchronous,
  deepLink,
  player,
  progressSync,
}

enum FailureCategory { timeout, network, platform, unexpected }

enum FailureOperation {
  api,
  personalData,
  devSession,
  channel,
  migrations,
  orientation,
  links,
  cast,
  progressSync,
  requiredStartup,
  optionalStartup,
  loadSession,
  render,
  callback,
  resolveLink,
  recoverPlayer,
  offlineDownloads,
}

/// Diário técnico local. O esquema fechado impede guardar mensagens, URLs,
/// stack traces, títulos, ids de conta/conteúdo e dados de requisições.
class FailureDiagnostics {
  FailureDiagnostics({
    this.capacity = 30,
    this.saveDelay = const Duration(milliseconds: 500),
  });
  static final instance = FailureDiagnostics();
  static const storageKey = 'failure_diagnostics_v1';
  final int capacity;
  final Duration saveDelay;
  final List<Map<String, Object>> _events = [];
  Future<void>? _initialization;
  Future<void> _writes = Future.value();
  Timer? _timer;

  List<Map<String, Object>> get recent =>
      List.unmodifiable(_events.map(Map<String, Object>.unmodifiable));

  void record(FailureArea area, FailureOperation operation, Object error) {
    final category = error is TimeoutException
        ? FailureCategory.timeout
        : error is DioException
        ? FailureCategory.network
        : error is PlatformException
        ? FailureCategory.platform
        : FailureCategory.unexpected;
    final now = DateTime.now().toUtc().toIso8601String();
    if (_events.isNotEmpty &&
        _events.last['area'] == area.name &&
        _events.last['operation'] == operation.name &&
        _events.last['category'] == category.name) {
      _events.last['count'] = ((_events.last['count'] as int) + 1).clamp(
        1,
        9999,
      );
      _events.last['time'] = now;
    } else {
      _events.add({
        'area': area.name,
        'operation': operation.name,
        'category': category.name,
        'time': now,
        'count': 1,
      });
    }
    _trim();
    if (_initialization != null) {
      _timer?.cancel();
      _timer = Timer(saveDelay, () => unawaited(flush()));
    }
  }

  void _trim() {
    if (_events.length > capacity) {
      _events.removeRange(0, _events.length - capacity);
    }
  }

  Future<void> initialize() => _initialization ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      final raw = prefs.getString(storageKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = <Map<String, Object>>[];
      // Reconstrói apenas campos conhecidos, descartando dados extras.
      for (final entry in decoded.take(30)) {
        if (entry is! Map ||
            !FailureArea.values.any((v) => v.name == entry['area']) ||
            !FailureOperation.values.any((v) => v.name == entry['operation']) ||
            !FailureCategory.values.any((v) => v.name == entry['category']) ||
            entry['time'] is! String ||
            entry['count'] is! int) {
          continue;
        }
        final time = DateTime.tryParse(entry['time'] as String);
        if (time == null) continue;
        restored.add({
          'area': entry['area'] as String,
          'operation': entry['operation'] as String,
          'category': entry['category'] as String,
          'time': time.toUtc().toIso8601String(),
          'count': (entry['count'] as int).clamp(1, 9999),
        });
      }
      _events.insertAll(0, restored);
      _trim();
    } catch (_) {
      // O diagnóstico nunca impede abrir o app nem gera outro diagnóstico.
    }
  }

  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    _writes = _writes.then((_) async {
      await initialize();
      try {
        final prefs = await SharedPreferences.getInstance().timeout(
          const Duration(seconds: 2),
        );
        await prefs
            .setString(storageKey, jsonEncode(_events))
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    });
    return _writes;
  }

  void dispose() {
    _timer?.cancel();
  }
}

/// Conserva o console de desenvolvimento; o diário local sempre usa apenas
/// metadados fechados, inclusive em release. Não envia nada para terceiros.
bool _diagnosticsInstalled = false;

void installFailureDiagnostics() {
  if (_diagnosticsInstalled) return;
  _diagnosticsInstalled = true;
  final previousFlutter = FlutterError.onError;
  final previousPlatform = PlatformDispatcher.instance.onError;
  FlutterError.onError = (details) {
    FailureDiagnostics.instance.record(
      FailureArea.framework,
      FailureOperation.render,
      details.exception,
    );
    if (kDebugMode) previousFlutter?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    FailureDiagnostics.instance.record(
      FailureArea.asynchronous,
      FailureOperation.callback,
      error,
    );
    if (previousPlatform != null) return previousPlatform(error, stack);
    return !kDebugMode;
  };
}
