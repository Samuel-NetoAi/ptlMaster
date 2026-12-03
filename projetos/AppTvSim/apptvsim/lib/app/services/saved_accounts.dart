import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_storage.dart';
import 'serial_queue.dart';

/// Conta lembrada neste aparelho (opção A: várias contas, sem perfis no
/// backend). Só metadados de exibição; tokens ficam no armazenamento seguro.
@immutable
class SavedAccount {
  const SavedAccount({
    required this.key,
    required this.email,
    required this.name,
    this.avatarUrl,
    required this.lastUsedAt,
  });

  /// Id da conta (ou e-mail, em sessões antigas sem id).
  final String key;
  final String email;
  final String name;
  final String? avatarUrl;
  final DateTime lastUsedAt;

  String get displayName => name.trim().isNotEmpty ? name : email;

  SavedAccount copyWith({
    String? email,
    String? name,
    String? avatarUrl,
    DateTime? lastUsedAt,
  }) => SavedAccount(
    key: key,
    email: email ?? this.email,
    name: name ?? this.name,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'email': email,
    'name': name,
    'avatar_url': avatarUrl,
    'last_used_at': lastUsedAt.toIso8601String(),
  };

  static SavedAccount? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key'];
    final email = raw['email'];
    if (key is! String || key.isEmpty || email is! String) return null;
    return SavedAccount(
      key: key,
      email: email,
      name: raw['name'] as String? ?? '',
      avatarUrl: raw['avatar_url'] as String?,
      lastUsedAt:
          DateTime.tryParse(raw['last_used_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Contas deste aparelho. A conta ativa usa a sessão normal do
/// [AuthStorage]; as demais têm a sessão guardada aqui até voltarem a ser
/// usadas ("estacionadas").
class SavedAccounts extends ChangeNotifier {
  SavedAccounts({FlutterSecureStorage? secure})
    : _secure = secure ?? const FlutterSecureStorage();

  static SavedAccounts instance = SavedAccounts();

  static const maxAccounts = 5;
  static const _listKey = 'saved_accounts_v1';
  static const _vaultPrefix = 'saved_account_session_v1_';

  final FlutterSecureStorage _secure;
  final _queue = SerialQueue();
  List<SavedAccount> _accounts = const [];
  bool _loaded = false;

  /// Mais recente primeiro.
  List<SavedAccount> get accounts => List.unmodifiable(_accounts);

  static String _vaultKey(String accountKey) =>
      '$_vaultPrefix${sha256.convert(utf8.encode(accountKey)).toString().substring(0, 32)}';

  Future<List<SavedAccount>> load() => _queue.run(() async {
    await _ensureLoaded();
    return accounts;
  });

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_listKey);
    var list = <SavedAccount>[];
    if (raw != null) {
      try {
        list = (jsonDecode(raw) as List)
            .map(SavedAccount.tryParse)
            .whereType<SavedAccount>()
            .toList();
      } catch (_) {}
    }
    _accounts = _sorted(list);
    _loaded = true;
    notifyListeners();
  }

  static List<SavedAccount> _sorted(List<SavedAccount> list) =>
      list..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));

  Future<void> _write(List<SavedAccount> list) async {
    _accounts = _sorted(list);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _listKey,
      jsonEncode(_accounts.map((account) => account.toJson()).toList()),
    );
    notifyListeners();
  }

  /// Chave da conta da sessão ativa, ou null sem sessão.
  static Future<String?> currentKey() async {
    final storage = AuthStorage.instance;
    if (!await storage.hasToken()) return null;
    final id = await storage.getAccountId();
    if (id != null && id.isNotEmpty) return id;
    final email = await storage.getAccountEmail();
    return email == null || email.isEmpty ? null : email;
  }

  /// Registra/atualiza a conta ativa (login, carga do perfil, edição).
  Future<void> rememberCurrent({
    String? email,
    String? name,
    String? avatarUrl,
  }) => _queue.run(() async {
    await _ensureLoaded();
    final key = await currentKey();
    if (key == null) return;
    final storedEmail =
        email ?? await AuthStorage.instance.getAccountEmail() ?? '';
    final now = DateTime.now().toUtc();
    final existing = _accounts.where((a) => a.key == key).firstOrNull;
    final updated =
        existing?.copyWith(
          email: storedEmail.isEmpty ? null : storedEmail,
          name: name,
          avatarUrl: avatarUrl,
          lastUsedAt: now,
        ) ??
        SavedAccount(
          key: key,
          email: storedEmail,
          name: name ?? '',
          avatarUrl: avatarUrl,
          lastUsedAt: now,
        );
    await _write([..._accounts.where((a) => a.key != key), updated]);
  });

  /// Guarda a sessão ativa para poder voltar a ela sem novo login.
  Future<bool> parkCurrent() => _queue.run(() async {
    final key = await currentKey();
    final session = await AuthStorage.instance.exportSession();
    if (key == null || session == null) return false;
    await _secure.write(key: _vaultKey(key), value: jsonEncode(session));
    return true;
  });

  Future<bool> hasParkedSession(String key) async =>
      await _secure.read(key: _vaultKey(key)) != null;

  /// Retira a sessão guardada (ela volta a ser a sessão ativa).
  Future<Map<String, String>?> takeParkedSession(String key) =>
      _queue.run(() async {
        final raw = await _secure.read(key: _vaultKey(key));
        if (raw == null) return null;
        await _secure.delete(key: _vaultKey(key));
        try {
          return (jsonDecode(raw) as Map).map(
            (k, v) => MapEntry(k as String, v as String),
          );
        } catch (_) {
          return null;
        }
      });

  /// Lê sem retirar (para revogar no servidor ao remover do aparelho).
  Future<Map<String, String>?> peekParkedSession(String key) async {
    final raw = await _secure.read(key: _vaultKey(key));
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map).map(
        (k, v) => MapEntry(k as String, v as String),
      );
    } catch (_) {
      return null;
    }
  }

  /// Esquece a conta neste aparelho (lista e sessão guardada).
  Future<void> forget(String key) => _queue.run(() async {
    await _ensureLoaded();
    await _secure.delete(key: _vaultKey(key));
    await _write(_accounts.where((a) => a.key != key).toList());
  });

  @visibleForTesting
  void resetForTest() {
    _accounts = const [];
    _loaded = false;
  }
}
