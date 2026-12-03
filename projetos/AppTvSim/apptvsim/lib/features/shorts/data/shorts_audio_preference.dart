import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferência de áudio (com/sem som) do Explorar — compartilhada entre
/// [ExploreTab] (vários controllers em memória) e [ShortDetailPage] (um só),
/// pra manter o mesmo estado ao alternar entre as duas telas. Persistida:
/// ninguém quer remutar toda vez que reabre o app.
class ShortsAudioPreference extends ChangeNotifier {
  ShortsAudioPreference._();
  static final instance = ShortsAudioPreference._();

  static const _key = 'shorts_muted_v1';

  bool _isMuted = false;
  bool _loaded = false;

  bool get isMuted => _isMuted;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _isMuted = prefs.getBool(_key) ?? false;
    _loaded = true;
    notifyListeners();
  }

  Future<void> toggle() async {
    _isMuted = !_isMuted;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, _isMuted);
  }
}
