import 'dart:convert';

import '../../../app/services/personal_data_storage.dart';

/// Diário por conta/API/canal. Cada episódio mantém sua posição mais recente.
class PlaybackProgressStorage {
  PlaybackProgressStorage._();
  static final instance = PlaybackProgressStorage._();
  static const _kind = 'playback_progress';
  int _sequence = 0;

  Future<Map<String, dynamic>> save({
    required String contentId,
    String? episodeId,
    required int positionSeconds,
    required bool completed,
    int? durationSeconds,
    String? canalId,
    String? contentTitle,
    String? thumbnailUrl,
    String? playbackId,
  }) async {
    final entry = <String, dynamic>{
      'content_id': contentId,
      'content_title': ?contentTitle,
      'thumbnail_url': ?thumbnailUrl,
      'episode_id': episodeId,
      'position_seconds': positionSeconds < 0 ? 0 : positionSeconds,
      'completed': completed,
      if (durationSeconds != null && durationSeconds > 0)
        'duration_seconds': durationSeconds,
      'version': '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}',
      'pending': true,
      'playback_id': ?playbackId,
    };
    await PersonalDataStorage.instance.update(_kind, (values) {
      values.removeWhere((value) {
        final old = _decode(value);
        return old?['content_id'] == contentId &&
            old?['episode_id'] == episodeId;
      });
      return [...values, jsonEncode(entry)];
    }, canalId: canalId);
    return entry;
  }

  Future<List<Map<String, dynamic>>> read({String? canalId}) async =>
      (await PersonalDataStorage.instance.read(
        _kind,
        canalId: canalId,
      )).map(_decode).whereType<Map<String, dynamic>>().toList();

  /// Confirma somente a versão enviada; resposta antiga não apaga recuo novo.
  Future<void> acknowledge(String version, {String? canalId}) async {
    await PersonalDataStorage.instance.update(
      _kind,
      (values) => values.map((value) {
        final entry = _decode(value);
        if (entry?['version'] != version) return value;
        return jsonEncode({...entry!, 'pending': false});
      }).toList(),
      canalId: canalId,
    );
  }

  /// Estado remoto prevalece após conflito; histórico anterior fica confirmado.
  Future<void> adoptRemote(
    String contentId,
    Map<String, dynamic> remote, {
    String? canalId,
  }) async {
    await PersonalDataStorage.instance.update(_kind, (values) {
      final entries = values
          .map(_decode)
          .whereType<Map<String, dynamic>>()
          .toList();
      final indices = [
        for (var i = 0; i < entries.length; i++)
          if (entries[i]['content_id'] == contentId) i,
      ];
      for (final i in indices) {
        entries[i] = {...entries[i], 'pending': false};
      }
      if (indices.isNotEmpty) {
        final i = indices.last;
        entries[i] = {...entries[i], ...remote, 'pending': false};
      }
      return entries.map(jsonEncode).toList();
    }, canalId: canalId);
  }

  Map<String, dynamic>? _decode(String value) {
    try {
      final entry = jsonDecode(value) as Map<String, dynamic>;
      if (entry['content_id'] is! String ||
          entry['version'] is! String ||
          entry['position_seconds'] is! int ||
          entry['completed'] is! bool ||
          (entry['episode_id'] != null && entry['episode_id'] is! String) ||
          (entry['duration_seconds'] != null &&
              entry['duration_seconds'] is! int)) {
        return null;
      }
      return entry;
    } catch (_) {
      return null;
    }
  }
}
