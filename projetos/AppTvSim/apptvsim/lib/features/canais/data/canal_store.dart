import '../../../app/channel_availability.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/canal.dart';

/// Canal escolhido no launcher, persistido como objeto completo (não só o
/// id). `ChangeNotifier` permite que superfícies dependentes do canal reajam
/// quando ele troca. Lembrado entre sessões; logout limpa (ver
/// `UserSettingsRepository.logout`).
class CanalStore extends ChangeNotifier {
  CanalStore._();
  static final instance = CanalStore._();

  static const _key = 'selected_canal_v1';

  Canal? _current;
  bool _loaded = false;

  Canal? get current =>
      _current != null && ChannelAvailability.allows(_current!.slug)
      ? _current
      : null;
  bool get isLoaded => _loaded;

  /// Chamado uma vez no `main.dart`, antes do `runApp`, para disponibilizar o
  /// canal persistido desde o primeiro frame.
  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        _current = Canal.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        _current = null;
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> select(Canal canal) async {
    if (!ChannelAvailability.allows(canal.slug)) return;
    _current = canal;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(canal.toJson()));
    notifyListeners();
  }

  Future<void> clear() async {
    if (_current == null) return;
    _current = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
    notifyListeners();
  }
}
