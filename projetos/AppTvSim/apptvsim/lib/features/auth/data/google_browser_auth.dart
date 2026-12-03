import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/network/api_client.dart';
import '../../../app/network/api_config.dart';
import '../../../app/services/auth_storage.dart';

class GoogleBrowserFailure implements Exception {
  const GoogleBrowserFailure(this.code, this.message, {this.retryable = false});
  final String code;
  final String message;
  final bool retryable;
}

class PendingGoogleLogin {
  const PendingGoogleLogin({
    required this.id,
    required this.verifier,
    required this.expiresAt,
  });
  final String id;
  final String verifier;
  final DateTime expiresAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'verifier': verifier,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  static PendingGoogleLogin fromJson(Map<String, dynamic> json) =>
      PendingGoogleLogin(
        id: json['id'] as String,
        verifier: json['verifier'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String),
      );
}

abstract interface class GoogleLoginStore {
  Future<PendingGoogleLogin?> read();
  Future<void> write(PendingGoogleLogin pending);
  Future<void> clear();
}

class SecureGoogleLoginStore implements GoogleLoginStore {
  static const _key = 'google_browser_pending_v1';
  final _storage = const FlutterSecureStorage();

  @override
  Future<PendingGoogleLogin?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return PendingGoogleLogin.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(PendingGoogleLogin pending) =>
      _storage.write(key: _key, value: jsonEncode(pending.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class GoogleBrowserAuth {
  GoogleBrowserAuth({
    required this.dio,
    required this.store,
    required this.deviceId,
    required this.openBrowser,
  });

  static final instance = GoogleBrowserAuth(
    dio: ApiClient.instance.dio,
    store: SecureGoogleLoginStore(),
    deviceId: AuthStorage.instance.getOrCreateDeviceId,
    openBrowser: (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
  );

  final Dio dio;
  final GoogleLoginStore store;
  final Future<String> Function() deviceId;
  final Future<bool> Function(Uri uri) openBrowser;
  _GoogleCompletion? _completion;

  /// Libera a resposta em memória somente depois de a sessão estar salva.
  void acknowledgeCompletion(PendingGoogleLogin pending) {
    if (_completion?.matches(pending) ?? false) _completion = null;
  }

  // Navigation hint only. The persisted verifier remains the authority.
  static bool returnRequested = false;

  static String challengeFor(String verifier) => base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  static bool isReturnLink(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == ApiConfig.shortsPublicHost &&
      uri.path == '/auth/google/complete' &&
      !uri.hasQuery &&
      !uri.hasFragment;

  Future<PendingGoogleLogin?> restore() async {
    final pending = await store.read();
    if (pending != null && !pending.expiresAt.isAfter(DateTime.now())) {
      await store.clear();
      throw const GoogleBrowserFailure(
        'GOOGLE_FLOW_EXPIRED',
        'O tempo para entrar terminou. Tente novamente.',
      );
    }
    return pending;
  }

  Future<PendingGoogleLogin> start() async {
    _completion = null;
    final verifier = base64Url
        .encode(List<int>.generate(32, (_) => Random.secure().nextInt(256)))
        .replaceAll('=', '');
    final data = await _post('start', {
      'code_challenge': challengeFor(verifier),
      'device_name': await deviceId(),
    });
    final pending = PendingGoogleLogin(
      id: data['transaction_id'] as String,
      verifier: verifier,
      expiresAt: DateTime.parse(data['expires_at'] as String),
    );
    final browserUri = Uri.parse(data['browser_url'] as String);
    final api = Uri.parse(dio.options.baseUrl);
    if (browserUri.scheme != 'https' ||
        browserUri.origin != api.origin ||
        browserUri.path != '/auth/google/browser/start') {
      throw const GoogleBrowserFailure(
        'GOOGLE_BROWSER_URL_INVALID',
        'Não foi possível abrir uma página de login segura.',
      );
    }
    await store.write(pending);
    try {
      if (!await openBrowser(browserUri)) {
        throw StateError('browser unavailable');
      }
    } catch (_) {
      await cancel(pending);
      throw const GoogleBrowserFailure(
        'GOOGLE_BROWSER_OPEN_FAILED',
        'Não foi possível abrir o navegador. Tente novamente.',
      );
    }
    return pending;
  }

  Map<String, dynamic> _proof(PendingGoogleLogin pending) => {
    'transaction_id': pending.id,
    'code_verifier': pending.verifier,
  };

  Future<Map<String, dynamic>?> complete(
    PendingGoogleLogin pending, {
    String? linkCode,
  }) {
    if (!pending.expiresAt.isAfter(DateTime.now())) {
      acknowledgeCompletion(pending);
      return Future.error(
        const GoogleBrowserFailure(
          'GOOGLE_FLOW_EXPIRED',
          'O tempo para entrar terminou. Tente novamente.',
        ),
      );
    }
    final current = _completion;
    if (current != null && current.matches(pending)) {
      return current.result.future;
    }
    final attempt = _GoogleCompletion(pending);
    _completion = attempt;
    unawaited(_completeAttempt(attempt, linkCode));
    return attempt.result.future;
  }

  Future<void> _completeAttempt(
    _GoogleCompletion attempt,
    String? linkCode,
  ) async {
    try {
      final data = await _post('complete', {
        ..._proof(attempt.pending),
        'link_code': ?linkCode,
      });
      final session = data['status'] == 'pending' ? null : data;
      // Pending e erros podem ser consultados novamente. Uma sessão emitida
      // é compartilhada até ser salva: a API consome a autorização uma vez.
      if (session == null && identical(_completion, attempt)) {
        _completion = null;
      }
      attempt.result.complete(session);
    } catch (error, stack) {
      if (identical(_completion, attempt)) _completion = null;
      attempt.result.completeError(error, stack);
    }
  }

  Future<void> sendLinkCode(PendingGoogleLogin pending) async {
    await _post('link-code', _proof(pending));
  }

  Future<void> cancel(PendingGoogleLogin pending) async {
    acknowledgeCompletion(pending);
    try {
      await _post(
        'cancel',
        _proof(pending),
      ).timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // The server will expire an unreachable transaction automatically.
    } on GoogleBrowserFailure {
      // Local cancellation is immediate even if the server cannot be reached.
    } finally {
      await store.clear();
    }
  }

  Future<Map<String, dynamic>> _post(
    String action,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await dio.post<Map<String, dynamic>>(
        '/auth/google/browser/$action',
        data: body,
        options: Options(extra: {'skipAuth': true}),
      );
      return response.data!['data'] as Map<String, dynamic>;
    } on DioException catch (e) {
      final body = e.response?.data;
      final error = body is Map ? body['error'] : null;
      // Never log Dio exceptions: they carry verifiers and session responses.
      throw GoogleBrowserFailure(
        error is Map
            ? error['code'] as String? ?? 'GOOGLE_NETWORK_ERROR'
            : 'GOOGLE_NETWORK_ERROR',
        error is Map
            ? error['message'] as String? ??
                  'Não foi possível concluir o login.'
            : 'Sem conexão. Volte ao app e tente novamente.',
        retryable:
            e.response == null ||
            e.response!.statusCode == 429 ||
            (e.response!.statusCode ?? 0) >= 500,
      );
    }
  }
}

class _GoogleCompletion {
  _GoogleCompletion(this.pending);
  final PendingGoogleLogin pending;
  final result = Completer<Map<String, dynamic>?>();

  bool matches(PendingGoogleLogin other) =>
      pending.id == other.id && pending.verifier == other.verifier;
}
