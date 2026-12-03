import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../../../app/services/personal_data_storage.dart';
import '../../../app/services/session_service.dart';
import '../../../app/network/api_config.dart';

/// Mantém os dados mínimos usados pela central de parceiros antes que o
/// perfil remoto esteja disponível.
class LauncherProfileStore {
  LauncherProfileStore._();

  static final instance = LauncherProfileStore._();

  static const _currentAccountKey = 'launcher_current_account';
  static const _displayNamePrefix = 'launcher_display_name_v2_';
  static const _guestAccount = 'guest_local_profile';
  static const _legacyAuthenticatedAccount = 'authenticated_legacy_session';

  /// Define a conta que acabou de autenticar. O identificador não é salvo em
  /// texto puro dentro da chave do nome; ele é codificado antes de compor a
  /// chave do SharedPreferences.
  Future<void> beginAuthenticatedSession(String accountIdentifier) async {
    await PersonalDataStorage.instance.initializeLegacyOwner();
    final preferences = await SharedPreferences.getInstance();
    final account = accountIdentifier.trim().toLowerCase();
    final canonicalAccount = _accountFor(preferences);
    final accountNameKey = _displayNameKey(
      preferences.getString('auth_account_id') == null
          ? account
          : canonicalAccount,
    );
    final legacyName = preferences.getString(_displayNameKey(account));
    if (!preferences.containsKey(accountNameKey) && legacyName != null) {
      await preferences.setString(accountNameKey, legacyName);
    }
    final guestNameKey = _displayNameKey(_guestAccount);
    final guestName = preferences.getString(guestNameKey)?.trim();

    // O nome é pedido antes do launcher, ainda como visitante. Ao autenticar,
    // leva essa escolha para a conta sem sobrescrever um nome que ela já
    // possua. Depois da transferência, outro usuário deste aparelho fará seu
    // próprio primeiro acesso ao sair da conta atual.
    if (!preferences.containsKey(accountNameKey) &&
        guestName != null &&
        guestName.isNotEmpty) {
      await preferences.setString(accountNameKey, guestName);
    }
    await preferences.remove(guestNameKey);
    await preferences.setString(_currentAccountKey, account);
  }

  Future<void> endAuthenticatedSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_currentAccountKey);
  }

  Future<String?> getDisplayName({required bool authenticated}) async {
    final preferences = await SharedPreferences.getInstance();
    final account = authenticated ? _accountFor(preferences) : _guestAccount;
    final value = preferences.getString(_displayNameKey(account))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> saveDisplayName(String name, {bool authenticated = true}) async {
    final revision = SessionService.instance.revision;
    final preferences = await SharedPreferences.getInstance();
    if (authenticated && !SessionService.instance.isCurrent(revision)) return;
    final account = authenticated ? _accountFor(preferences) : _guestAccount;
    await preferences.setString(_displayNameKey(account), name.trim());
  }

  Future<void> deleteCurrentAccountProfile() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_displayNameKey(_accountFor(preferences)));
    final email =
        preferences.getString('auth_account_email') ??
        preferences.getString(_currentAccountKey);
    if (email != null) await preferences.remove(_displayNameKey(email));
  }

  String _accountFor(SharedPreferences preferences) {
    final id = preferences.getString('auth_account_id');
    if (id != null) return jsonEncode([ApiConfig.activeBaseUrl, 'id', id]);
    return preferences.getString(_currentAccountKey) ??
        _legacyAuthenticatedAccount;
  }

  String _displayNameKey(String account) {
    final encoded = base64Url.encode(utf8.encode(account)).replaceAll('=', '');
    return '$_displayNamePrefix$encoded';
  }
}
