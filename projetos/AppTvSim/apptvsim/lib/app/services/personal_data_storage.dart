import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/canais/data/canal_store.dart';
import '../network/api_config.dart';
import 'serial_queue.dart';
import 'active_account_profile.dart';
import 'session_service.dart';

/// Dados locais por conta (identificador normalizado do launcher), API e canal.
/// Não sincroniza entre aparelhos. Dados sem dono conhecido não são herdados.
class PersonalDataStorage {
  PersonalDataStorage._();
  static final instance = PersonalDataStorage._();
  static const _legacyOwnerKey = 'personal_data_legacy_owner_v1';
  static const _prefix = 'personal_data_v1_';
  final _queue = SerialQueue();

  String _hash(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();
  String _emailAccount(String email) =>
      _hash([ApiConfig.activeBaseUrl, 'email', email.trim().toLowerCase()]);
  String? _account(SharedPreferences prefs, {bool withProfile = true}) {
    if (prefs.getBool('auth_has_token') != true) return 'guest';
    final id = prefs.getString('auth_account_id');
    if (id != null && id.isNotEmpty) {
      return _hash([ApiConfig.activeBaseUrl, 'id', id]) +
          (withProfile ? ActiveAccountProfile.suffix(prefs) : '');
    }
    final email = prefs.getString('launcher_current_account')?.trim();
    return email == null || email.isEmpty ? null : _emailAccount(email);
  }

  String _key(String kind, String account, String channel) =>
      '$_prefix${account}_${_hash([ApiConfig.activeBaseUrl, kind, channel])}';

  String _channel(String? id) {
    final canal = CanalStore.instance.current;
    if ((id == '' || id == 'tv-sim-brasil') && canal?.slug == 'tv-sim-brasil') {
      return canal!.id;
    }
    return id ?? canal?.id ?? 'sem-canal';
  }

  Future<void> _migrateKnownLegacy(SharedPreferences prefs) async {
    var owner = prefs.getString(_legacyOwnerKey);
    final current = _account(prefs, withProfile: false);
    final verifiedEmail = prefs.getString('auth_account_email');
    // A sessão legada só conhecia o e-mail. Após login com resposta canônica,
    // transfere esse namespace ao UUID confirmado para a mesma conta.
    final emailOwner = verifiedEmail == null
        ? null
        : _emailAccount(verifiedEmail);
    if (current != null &&
        current != 'guest' &&
        emailOwner != null &&
        current != emailOwner) {
      for (final key
          in prefs
              .getKeys()
              .where((key) => key.startsWith('$_prefix${emailOwner}_'))
              .toList()) {
        final target = key.replaceFirst(
          '$_prefix${emailOwner}_',
          '$_prefix${current}_',
        );
        if (!prefs.containsKey(target) &&
            !await prefs.setStringList(target, prefs.getStringList(key)!)) {
          throw StateError('Não foi possível migrar dados locais.');
        }
        await prefs.remove(key);
      }
      if (owner == emailOwner) {
        owner = current;
        await prefs.setString(_legacyOwnerKey, current);
      }
    }
    if (owner == null || owner == 'unowned') return;
    final primary = _channel('tv-sim-brasil');
    final legacyKeys = prefs.getKeys().toList();
    bool isGlobal(String key) =>
        key == 'watchlist_content_ids' ||
        key == 'removed_downloaded_episode_ids' ||
        key == 'recent_searches';
    // A versão por canal prevalece sobre o formato global mais antigo.
    legacyKeys.sort(
      (a, b) => (isGlobal(a) ? 1 : 0).compareTo(isGlobal(b) ? 1 : 0),
    );
    for (final oldKey in legacyKeys) {
      String? kind;
      String? channel;
      if (oldKey == 'watchlist_content_ids') {
        kind = 'watchlist';
        channel = primary;
      }
      if (oldKey.startsWith('watchlist_content_ids_v2_')) {
        kind = 'watchlist';
        channel = oldKey.substring('watchlist_content_ids_v2_'.length);
      }
      if (oldKey == 'removed_downloaded_episode_ids') {
        kind = 'downloads';
        channel = primary;
      }
      if (oldKey.startsWith('removed_downloaded_episode_ids_v2_')) {
        kind = 'downloads';
        channel = oldKey.substring('removed_downloaded_episode_ids_v2_'.length);
      }
      if (oldKey.startsWith('short_favorite_ids_v1_')) {
        kind = 'shorts';
        channel = oldKey.substring('short_favorite_ids_v1_'.length);
      }
      if (oldKey == 'recent_searches') {
        kind = 'search';
        channel = primary;
      }
      if (oldKey.startsWith('recent_searches:')) {
        kind = 'search';
        channel = oldKey.substring('recent_searches:'.length);
      }
      if (kind == null || channel == null) continue;
      final values = prefs.getStringList(oldKey);
      if (values == null) continue;
      final target = _key(kind, owner, channel);
      if (!prefs.containsKey(target) &&
          !await prefs.setStringList(target, values)) {
        throw StateError('Não foi possível migrar dados locais.');
      }
      await prefs.remove(oldKey);
    }
  }

  /// Executar no boot e ANTES de um novo login; só a sessão antiga já ativa
  /// pode reivindicar dados do formato anterior sem identificador de conta.
  Future<void> initializeLegacyOwner() => _queue.run(() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_legacyOwnerKey)) return;
    final account = _account(prefs, withProfile: false);
    await prefs.setString(
      _legacyOwnerKey,
      account == null || account == 'guest' ? 'unowned' : account,
    );
  });

  Future<List<String>> read(
    String kind, {
    String? canalId,
    List<String> legacyKeys = const [],
  }) => _access(kind, canalId: canalId, legacyKeys: legacyKeys);

  Future<List<String>> update(
    String kind,
    List<String> Function(List<String>) change, {
    String? canalId,
    List<String> legacyKeys = const [],
  }) => _access(kind, canalId: canalId, legacyKeys: legacyKeys, change: change);

  Future<void> clear(String kind, {String? canalId}) async {
    await update(kind, (_) => [], canalId: canalId);
  }

  Future<List<String>> _access(
    String kind, {
    String? canalId,
    List<String> legacyKeys = const [],
    List<String> Function(List<String>)? change,
  }) {
    final revision = SessionService.instance.revision;
    final channel = _channel(canalId);
    return _queue.run(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!SessionService.instance.isCurrent(revision)) return <String>[];
      final account = _account(prefs);
      if (account == null) return <String>[];
      await _migrateKnownLegacy(prefs);
      final key = _key(kind, account, channel);
      var values = prefs.getStringList(key);
      if (values == null &&
          CanalStore.instance.current?.slug == 'tv-sim-brasil' &&
          channel == CanalStore.instance.current?.id) {
        final alias = _key(kind, account, 'tv-sim-brasil');
        final old = prefs.getStringList(alias);
        if (old != null) {
          await prefs.setStringList(key, old);
          await prefs.remove(alias);
          values = old;
        }
      }
      if (values == null && prefs.getString(_legacyOwnerKey) == account) {
        for (final legacy in legacyKeys) {
          final old = prefs.getStringList(legacy);
          if (old == null) continue;
          values = old;
          if (!await prefs.setStringList(key, old)) {
            throw StateError('Não foi possível migrar dados locais.');
          }
          await prefs.remove(legacy);
          break;
        }
      }
      final current = values ?? <String>[];
      if (change == null) return current;
      final updated = change(List.of(current));
      if (!SessionService.instance.isCurrent(revision)) return <String>[];
      if (!await prefs.setStringList(key, updated)) {
        throw StateError('Não foi possível salvar dados locais.');
      }
      return updated;
    });
  }

  /// Caminho relativo `<conta>/<api+canal>` para arquivos pessoais em disco
  /// (downloads offline), com os mesmos hashes das chaves acima. Null para
  /// visitante, sessão sem conta identificada ou sessão já substituída.
  Future<String?> fileScope({String? canalId}) {
    final revision = SessionService.instance.revision;
    final channel = _channel(canalId);
    return _queue.run(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!SessionService.instance.isCurrent(revision)) return null;
      final account = _account(prefs);
      if (account == null || account == 'guest') return null;
      final base = _account(prefs, withProfile: false)!;
      final suffix = ActiveAccountProfile.suffix(prefs);
      final root = suffix.isEmpty ? base : '$base/profiles/$suffix';
      return '$root/${_hash([ApiConfig.activeBaseUrl, 'files', channel])}';
    });
  }

  /// Diretório da conta atual (todos os canais), para exclusão de conta.
  Future<String?> currentAccountFileScope() => _queue.run(() async {
    final prefs = await SharedPreferences.getInstance();
    final account = _account(prefs, withProfile: false);
    return account == null || account == 'guest' ? null : account;
  });

  /// Exclusão de conta remove todos os canais dessa conta. Logout preserva
  /// os dados identificados e apenas desassocia a sessão ativa.
  Future<void> deleteCurrentAccount() => _queue.run(() async {
    final prefs = await SharedPreferences.getInstance();
    final account = _account(prefs, withProfile: false);
    if (account == null || account == 'guest') return;
    await _migrateKnownLegacy(prefs);
    for (final key
        in prefs
            .getKeys()
            .where((key) => key.startsWith('$_prefix${account}_'))
            .toList()) {
      await prefs.remove(key);
    }
  });

  Future<void> discardUnscopedLegacy() => _queue.run(() async {
    final prefs = await SharedPreferences.getInstance();
    // Migra todos os canais de um dono conhecido, inclusive os que não foram
    // abertos nesta sessão. Formatos sem dono ficam inacessíveis, sem atribuir
    // os dados ao próximo login nem apagar material de origem desconhecida.
    await _migrateKnownLegacy(prefs);
    await prefs.setString(_legacyOwnerKey, 'unowned');
  });
}
