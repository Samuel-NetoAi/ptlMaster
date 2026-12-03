import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Duração medida pelo player, não a estimativa editorial do catálogo.
/// Guarda apenas uma característica do vídeo, sem posição ou dados de usuário.
abstract final class PlaybackDurationStorage {
  static String _key(String? canalId, String contentId, String? episodeId) =>
      'playback_duration_v1_${jsonEncode([canalId, contentId, episodeId])}';

  static Future<void> record({
    required String? canalId,
    required String contentId,
    required String? episodeId,
    required int seconds,
  }) async {
    if (seconds <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final key = _key(canalId, contentId, episodeId);
    if (prefs.getInt(key) != seconds) await prefs.setInt(key, seconds);
  }

  static Future<int?> read({
    required String? canalId,
    required String contentId,
    required String? episodeId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key(canalId, contentId, episodeId));
  }
}
