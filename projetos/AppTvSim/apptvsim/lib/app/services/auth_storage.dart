import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'serial_queue.dart';
import 'session_service.dart';

class AuthStorage {
  AuthStorage._();
  static final instance = AuthStorage._();

  // encryptedSharedPreferences foi removido do AndroidOptions (deprecated
  // desde flutter_secure_storage 10, será removido na v11) — a lib migra
  // os dados automaticamente pra cifra nova no primeiro acesso.
  final _storage = const FlutterSecureStorage();
  final _writes = SerialQueue();

  static const _keyAccessToken = 'access_token';
  static const _keyRefreshToken = 'refresh_token';
  static const _keyExpiresAt = 'expires_at';
  static const _keyDeviceId = 'auth_device_id';
  // Fast flag in SharedPreferences — avoids touching SecureStorage at startup
  static const _keyHasToken = 'auth_has_token';
  static const _keyIsAdmin = 'auth_is_admin';
  static const _keyAdminRole = 'auth_admin_role';
  static const _keyAccountId = 'auth_account_id';
  static const _keyAccountEmail = 'auth_account_email';

  Future<String?> getAccessToken() => _storage.read(key: _keyAccessToken);
  Future<String?> getRefreshToken() => _storage.read(key: _keyRefreshToken);

  /// Identificador estável por instalação, enviado como `device_name` no
  /// login/register. O backend usa esse nome pra isolar sessões por
  /// dispositivo (`access:{device}` / `refresh:{device}`) — sem ele, todo
  /// login cai no device "default" e derruba a sessão de qualquer outra
  /// instalação da mesma conta (emulador de dev vs. celular do usuário,
  /// por exemplo).
  Future<String> getOrCreateDeviceId() => _writes.run(() async {
    final existing = await _storage.read(key: _keyDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;

    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await _storage.write(key: _keyDeviceId, value: id);
    return id;
  });

  Future<bool> isAdmin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsAdmin) ?? false;
  }

  Future<String?> getAdminRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAdminRole);
  }

  /// Atualiza somente a autorização administrativa confirmada pelo backend,
  /// sem regravar ou renovar os tokens da sessão.
  Future<void> saveAdminAccess({required bool isAdmin, String? adminRole}) {
    final revision = SessionService.instance.revision;
    return _writes.run(() async {
      if (!SessionService.instance.isCurrent(revision)) return;
      final prefs = await SharedPreferences.getInstance();
      if (!SessionService.instance.isCurrent(revision)) return;
      await Future.wait([
        prefs.setBool(_keyIsAdmin, isAdmin),
        if (isAdmin && adminRole != null)
          prefs.setString(_keyAdminRole, adminRole)
        else
          prefs.remove(_keyAdminRole),
      ]);
    });
  }

  /// Fast check using SharedPreferences — safe to call at app startup.
  Future<bool> hasToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyHasToken) ?? false;
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresIn,
    bool? isAdmin,
    String? adminRole,
    String? accountId,
    String? accountEmail,
  }) {
    final revision = SessionService.instance.revision;
    return _writes.run(() async {
      if (!SessionService.instance.isCurrent(revision)) {
        throw StateError('Sessão encerrada.');
      }
      final expiresAt = DateTime.now()
          .add(Duration(seconds: expiresIn))
          .toIso8601String();
      await Future.wait([
        _storage.write(key: _keyAccessToken, value: accessToken),
        _storage.write(key: _keyRefreshToken, value: refreshToken),
        _storage.write(key: _keyExpiresAt, value: expiresAt),
      ]);
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        prefs.setBool(_keyHasToken, true),
        if (accountId != null)
          prefs.setString(_keyAccountId, accountId)
        else if (isAdmin != null)
          prefs.remove(_keyAccountId),
        if (accountEmail != null)
          prefs.setString(_keyAccountEmail, accountEmail.trim().toLowerCase())
        else if (isAdmin != null)
          prefs.remove(_keyAccountEmail),
        prefs.setString(_keyExpiresAt, expiresAt),
        if (isAdmin != null) prefs.setBool(_keyIsAdmin, isAdmin),
        if (isAdmin != null && adminRole != null)
          prefs.setString(_keyAdminRole, adminRole)
        else if (isAdmin != null)
          prefs.remove(_keyAdminRole),
      ]);
      if (!SessionService.instance.isCurrent(revision)) {
        throw StateError('Sessão encerrada.');
      }
    });
  }

  Future<String?> getAccountId() async =>
      (await SharedPreferences.getInstance()).getString(_keyAccountId);

  Future<String?> getAccountEmail() async =>
      (await SharedPreferences.getInstance()).getString(_keyAccountEmail);

  /// Cópia da sessão ativa para guardar enquanto outra conta usa o app
  /// (várias contas no aparelho). Null quando não há sessão.
  Future<Map<String, String>?> exportSession() => _writes.run(() async {
    final access = await _storage.read(key: _keyAccessToken);
    final refresh = await _storage.read(key: _keyRefreshToken);
    if (access == null || refresh == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return {
      'access_token': access,
      'refresh_token': refresh,
      'expires_at':
          await _storage.read(key: _keyExpiresAt) ??
          prefs.getString(_keyExpiresAt) ??
          '',
      'account_id': ?prefs.getString(_keyAccountId),
      'account_email': ?prefs.getString(_keyAccountEmail),
      'is_admin': '${prefs.getBool(_keyIsAdmin) ?? false}',
      'admin_role': ?prefs.getString(_keyAdminRole),
    };
  });

  /// Reinstala uma sessão guardada por [exportSession]. Usado só na troca de
  /// conta, dentro de `SessionService.replaceSession` (revisão já avançada).
  Future<void> restoreSession(Map<String, String> session) => _writes.run(
    () async {
      final expiresAt = session['expires_at'] ?? '';
      await Future.wait([
        _storage.write(key: _keyAccessToken, value: session['access_token']),
        _storage.write(key: _keyRefreshToken, value: session['refresh_token']),
        _storage.write(key: _keyExpiresAt, value: expiresAt),
      ]);
      final prefs = await SharedPreferences.getInstance();
      final id = session['account_id'];
      final email = session['account_email'];
      final role = session['admin_role'];
      await Future.wait([
        prefs.setBool(_keyHasToken, true),
        prefs.setString(_keyExpiresAt, expiresAt),
        id == null
            ? prefs.remove(_keyAccountId)
            : prefs.setString(_keyAccountId, id),
        email == null
            ? prefs.remove(_keyAccountEmail)
            : prefs.setString(_keyAccountEmail, email),
        prefs.setBool(_keyIsAdmin, session['is_admin'] == 'true'),
        role == null
            ? prefs.remove(_keyAdminRole)
            : prefs.setString(_keyAdminRole, role),
      ]);
    },
  );

  Future<bool> isTokenExpired() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyExpiresAt);
    if (raw == null) return true;
    final expiresAt = DateTime.tryParse(raw);
    if (expiresAt == null) return true;
    // Renew 60s early to avoid edge-case expiry during a request
    return DateTime.now().isAfter(
      expiresAt.subtract(const Duration(seconds: 60)),
    );
  }

  Future<void> clear() => _writes.run(() async {
    // O id de instalação permanece estável; remover só os dados da sessão.
    await Future.wait([
      _storage.delete(key: _keyAccessToken),
      _storage.delete(key: _keyRefreshToken),
      _storage.delete(key: _keyExpiresAt),
      _storage.delete(key: 'google_browser_pending_v1'),
    ]);
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.remove(_keyHasToken),
      prefs.remove(_keyExpiresAt),
      prefs.remove(_keyIsAdmin),
      prefs.remove(_keyAdminRole),
      prefs.remove(_keyAccountId),
      prefs.remove(_keyAccountEmail),
    ]);
  });
}
