import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_config.dart';
import 'session_service.dart';

/// Selected profile is bound to the authenticated account AND API.
abstract final class ActiveAccountProfile {
  static String? key(SharedPreferences prefs) {
    final account = prefs.getString('auth_account_id');
    if (prefs.getBool('auth_has_token') != true || account == null) return null;
    return 'active_account_profile_v1_${sha256.convert(utf8.encode('${ApiConfig.activeBaseUrl}|$account'))}';
  }

  static Map<String, dynamic>? read(SharedPreferences prefs) {
    final k = key(prefs);
    if (k == null) return null;
    try {
      final raw = jsonDecode(prefs.getString(k) ?? 'null');
      if (raw is Map<String, dynamic> &&
          raw['id'] is String &&
          raw['is_primary'] is bool) {
        return raw;
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> id() async =>
      read(await SharedPreferences.getInstance())?['id'] as String?;
  static Future<void> select(
    String id,
    bool primary, {
    int? expectedRevision,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (expectedRevision != null &&
        !SessionService.instance.isCurrent(expectedRevision)) {
      throw StateError('Sessão alterada.');
    }
    final k = key(prefs);
    if (k == null) throw StateError('Conta indisponível.');
    if (!await prefs.setString(
      k,
      jsonEncode({'id': id, 'is_primary': primary}),
    )) {
      throw StateError('Não foi possível selecionar o perfil.');
    }
  }

  static Future<void> forgetCurrentAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final k = key(prefs);
    if (k != null) await prefs.remove(k);
    final account = prefs.getString('auth_account_id');
    if (account != null) {
      for (final name
          in prefs
              .getKeys()
              .where((name) => name.startsWith('profile_banner_v1_$account'))
              .toList()) {
        await prefs.remove(name);
      }
    }
  }

  static String suffix(SharedPreferences prefs) {
    final selected = read(prefs);
    if (selected == null || selected['is_primary'] == true) return '';
    return '_p${sha256.convert(utf8.encode(selected['id'] as String))}';
  }
}
