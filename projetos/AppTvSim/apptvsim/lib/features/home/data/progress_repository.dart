import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../../app/services/personal_data_storage.dart';
import '../../../app/services/session_service.dart';
import '../../player/data/playback_progress_storage.dart';
import 'models/progress_history_failure.dart';
import 'models/progress_entry.dart';
import 'catalog_repository.dart';
import '../../canais/data/canal_store.dart';
import '../../player/data/playback_duration_storage.dart';

class ProgressRepository {
  ProgressRepository._();
  static final instance = ProgressRepository._();

  int _reads = 0;

  Dio get _dio => ApiClient.instance.dio;

  Future<List<ProgressEntry>> getContinueWatching() async {
    final readVersion = ++_reads;
    final canalId = CanalStore.instance.current?.id;
    final revision = SessionService.instance.revision;
    void checkSession() {
      if (!SessionService.instance.isCurrent(revision)) {
        throw StateError('Sessão encerrada.');
      }
    }

    Future<List<Map<String, dynamic>>> local() async {
      try {
        final entries = await PlaybackProgressStorage.instance.read(
          canalId: canalId,
        );
        checkSession();
        return entries;
      } catch (_) {
        checkSession();
        return [];
      }
    }

    final before = await local();
    List<Map<String, dynamic>> data;
    bool unavailable = false;
    Map<String, dynamic> observedVersions = {};
    try {
      final response = await _dio.get(
        '/progress',
        queryParameters: {'per_page': 30, 'include_completed': true},
        options: Options(
          headers: {'X-Canal': ?canalId},
          extra: {'skipCanal': true, 'sessionRevision': revision},
        ),
      );
      data = (response.data['data'] as List).cast<Map<String, dynamic>>();
      checkSession();
    } catch (_) {
      checkSession();
      unavailable = true;
      try {
        final cache = await PersonalDataStorage.instance.read(
          'progress_catalog',
          canalId: canalId,
        );
        checkSession();
        final snapshot = cache.isEmpty ? null : jsonDecode(cache.single);
        if (snapshot is Map<String, dynamic>) {
          data = (snapshot['rows'] as List).cast<Map<String, dynamic>>();
          observedVersions = snapshot['versions'] as Map<String, dynamic>;
        } else {
          data = snapshot == null
              ? []
              : (snapshot as List).cast<Map<String, dynamic>>();
        }
      } catch (_) {
        checkSession();
        data = [];
      }
    }
    final after = await local();
    checkSession();
    final rows = {
      for (final row in data) (row['content'] as Map)['id'] as String: row,
    };
    final latest = <String, Map<String, dynamic>>{};
    for (final entry in after) {
      latest.remove(entry['content_id']);
      latest[entry['content_id'] as String] = entry;
    }
    final prioritized = <String>[];
    for (final entry in latest.values) {
      final id = entry['content_id'] as String;
      final old = before.where((item) => item['content_id'] == id).lastOrNull;
      if (unavailable &&
          entry['pending'] != true &&
          observedVersions[id] == entry['version']) {
        continue; // O snapshot já comparou essa versão local com o servidor.
      }
      if (!unavailable &&
          entry['pending'] != true &&
          old?['pending'] != true &&
          entry['version'] == old?['version']) {
        continue;
      }
      final previous = rows.remove(id);
      final content = previous?['content'] as Map<String, dynamic>?;
      if (content == null && entry['content_title'] == null) continue;
      prioritized.insert(0, id);
      rows[id] = {
        'content':
            content ??
            {
              'id': id,
              'title': entry['content_title'],
              'thumbnail_url': entry['thumbnail_url'] ?? '',
            },
        'progress': <String, dynamic>{
          if ((previous?['progress'] as Map?)?['episode_id'] ==
              entry['episode_id'])
            ...((previous?['progress'] as Map<String, dynamic>?) ?? {}),
          ...entry,
        },
      };
    }
    if (!unavailable) {
      try {
        final snapshot = jsonEncode({
          'rows': rows.values.toList(),
          'versions': latest.map((id, entry) => MapEntry(id, entry['version'])),
        });
        await PersonalDataStorage.instance.update(
          'progress_catalog',
          (existing) => readVersion == _reads ? [snapshot] : existing,
          canalId: canalId,
        );
      } catch (_) {
        /* A resposta válida continua disponível sem cache. */
      }
    }
    checkSession();
    try {
      final entries = await Future.wait(
        [
          ...prioritized.map((id) => rows[id]!),
          ...rows.entries
              .where((row) => !prioritized.contains(row.key))
              .map((row) => row.value),
        ].map((item) async {
          final json = item;
          final content = json['content'] as Map<String, dynamic>;
          final progress = json['progress'] as Map<String, dynamic>;
          int? measured;
          try {
            measured = await PlaybackDurationStorage.read(
              canalId: canalId,
              contentId: content['id'] as String,
              episodeId: progress['episode_id'] as String?,
            );
          } catch (_) {
            // Mantém o contrato da API se o armazenamento estiver indisponível.
          }
          return ProgressEntry.fromJson(
            json,
            measuredDurationSeconds: measured,
          );
        }),
      );
      final resolved = await Future.wait(
        entries.where((entry) => entry.positionSeconds > 0).map((entry) async {
          if (!entry.completed) return entry;
          if (entry.episodeId == null) return null;
          try {
            final detail = await CatalogRepository.instance.getContentDetail(
              entry.contentId,
            );
            return entry.nextEpisode(detail);
          } catch (_) {
            return null;
          }
        }),
      );
      checkSession();
      final result = resolved.whereType<ProgressEntry>().take(10).toList();
      if (unavailable) throw ProgressHistoryFailure(result);
      return result;
    } on ProgressHistoryFailure {
      rethrow;
    } catch (_) {
      checkSession();
      throw const ProgressHistoryFailure([]);
    }
  }
}
