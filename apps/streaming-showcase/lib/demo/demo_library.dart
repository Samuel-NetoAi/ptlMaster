import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/services/serial_queue.dart';
import '../features/player/data/models/playback_models.dart';
import 'catalog.dart';

class DemoLibrary extends ChangeNotifier {
  DemoLibrary(this.preferences);
  final SharedPreferences preferences;
  static const storageKey = 'streaming_showcase.library.v1';
  final _queue = SerialQueue();
  final Set<String> favorites = {};
  final Map<String, int> _positions = {};
  final Map<String, int> _lastEpisodes = {};
  String? error;

  Future<void> load() async {
    try {
      final raw = preferences.getString(storageKey);
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final known = demoCatalog.map((c) => c.id).toSet();
      if (data['favorites'] case final List values) {
        favorites.addAll(values.whereType<String>().where(known.contains));
      }
      if (data['positions'] case final Map values) {
        for (final entry in values.entries) {
          final id = entry.key.toString();
          if (!known.contains(id.split(':').first) ||
              !RegExp(r'^[a-z]+:[0-2]$').hasMatch(id)) {
            continue;
          }
          if (entry.value case final int value) {
            _positions[id] = value.clamp(0, 90);
          }
        }
      }
      if (data['lastEpisodes'] case final Map values) {
        for (final id in known) {
          final episode = values[id];
          if (episode is int && episode >= 0 && episode <= 2) {
            _lastEpisodes[id] = episode;
          }
        }
      }
    } on FormatException {
      error = 'Dados locais inválidos. A demonstração iniciou uma biblioteca vazia.';
    } catch (_) {
      error = 'Não foi possível ler os dados deste navegador ou aparelho.';
    }
    notifyListeners();
  }

  int position(String id, [int episode = 0]) => _positions['$id:$episode'] ?? 0;
  int lastEpisode(String id) => _lastEpisodes[id] ?? 0;
  bool hasProgress(String id) => _positions.entries.any(
    (entry) => entry.key.startsWith('$id:') && entry.value > 0,
  );
  PlaybackProgress progress(String id, [int episode = 0]) => PlaybackProgress(
    positionSeconds: position(id, episode),
    completed: position(id, episode) >= 89,
    durationSeconds: 90,
  );

  Future<void> toggleFavorite(String id) {
    if (!favorites.remove(id)) favorites.add(id);
    return _save();
  }

  Future<void> savePosition(String id, int episode, int seconds) {
    if (!demoCatalog.any((card) => card.id == id) ||
        episode < 0 ||
        episode > 2) {
      return Future.value();
    }
    _lastEpisodes[id] = episode;
    _positions['$id:$episode'] = seconds.clamp(0, 90);
    return _save();
  }

  Future<void> retrySave() => _save();
  Future<void> clear() {
    favorites.clear();
    _positions.clear();
    _lastEpisodes.clear();
    return _save();
  }

  Future<void> _save() {
    final payload = jsonEncode({
      'favorites': favorites.toList(),
      'positions': Map.of(_positions),
      'lastEpisodes': Map.of(_lastEpisodes),
    });
    notifyListeners();
    return _queue.run(() async {
      try {
        if (!await preferences.setString(storageKey, payload)) {
          throw StateError('Storage unavailable');
        }
        error = null;
      } catch (_) {
        error = 'Falha ao salvar: alterações disponíveis apenas nesta sessão.';
      }
      notifyListeners();
    });
  }
}
