import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../../app/services/session_service.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/personal_data_storage.dart';
import '../../../app/services/serial_queue.dart';
import 'playback_progress_storage.dart';
import '../../canais/data/canal_store.dart';
import 'models/playback_models.dart';
import 'playback_duration_storage.dart';

class PlayerRepository {
  PlayerRepository._();

  static final instance = PlayerRepository._();

  final _progressChanges = StreamController<void>.broadcast();
  Stream<void> get progressChanges => _progressChanges.stream;
  final _saves = SerialQueue();
  final _syncs = <String, Future<void>>{};

  Dio get _dio => ApiClient.instance.dio;
  static const _protocolKind = 'progress_protocol_v1';
  final _disabled = <String>{};
  String _operationId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<Map<String, dynamic>?> _protocol(
    String content,
    String? channel,
  ) async {
    final rows = await PersonalDataStorage.instance.read(
      _protocolKind,
      canalId: channel,
    );
    for (final row in rows) {
      try {
        final state = jsonDecode(row) as Map<String, dynamic>;
        if (state['content_id'] == content &&
            state['playback'] is String &&
            state['blocked'] is bool &&
            (state['revision'] == null ||
                (state['revision'] is int && state['revision'] >= 0))) {
          return state;
        }
      } catch (_) {
        /* formato inválido não autoriza envio */
      }
    }
    return null;
  }

  Future<void> _storeProtocol(
    Map<String, dynamic> state,
    String? channel,
  ) async {
    await PersonalDataStorage.instance.update(_protocolKind, (rows) {
      rows.removeWhere((row) {
        try {
          return (jsonDecode(row) as Map)['content_id'] == state['content_id'];
        } catch (_) {
          return true;
        }
      });
      return [...rows, jsonEncode(state)];
    }, canalId: channel);
  }

  Map<String, dynamic>? _remote(dynamic body) {
    final progress = body is Map ? ((body['data'] as Map?)?['progress']) : null;
    return progress is Map<String, dynamic> &&
            progress['revision'] is int &&
            progress['revision'] >= 0
        ? progress
        : null;
  }

  /// Somente abertura explícita, nunca retry, qualidade, retomada ou autoplay.
  /// Se falhar, a mídia/local continuam disponíveis, mas não há escrita remota.
  Future<String> beginExplicitPlayback(String contentId, {String? canalId}) {
    final revision = SessionService.instance.revision;
    final channel = canalId ?? CanalStore.instance.current?.id;
    final id = _operationId();
    return _saves.run(() async {
      if (!SessionService.instance.isCurrent(revision) ||
          !await AuthStorage.instance.hasToken()) {
        return id;
      }
      final previous = await _protocol(contentId, channel);
      final state = <String, dynamic>{
        'content_id': contentId,
        'playback': id,
        'blocked': true,
        'revision': null,
      };
      try {
        await _storeProtocol(state, channel);
        final response = await _dio.get(
          '/progress/$contentId',
          options: Options(
            headers: {'X-Canal': ?channel},
            extra: {'skipCanal': true, 'sessionRevision': revision},
          ),
        );
        if (!SessionService.instance.isCurrent(revision)) return id;
        final remote = _remote(response.data);
        if (remote == null) return id; // API antiga não autoriza escrita legada
        // A retomada offline só prevalece com revisão conhecida inalterada.
        // Isso escolhe posição para uma nova reprodução, não reenvia fila antiga.

        final entries = await PlaybackProgressStorage.instance.read(
          canalId: channel,
        );
        final latest = entries
            .where((e) => e['content_id'] == contentId)
            .lastOrNull;
        final opening =
            latest?['pending'] == true &&
                previous?['blocked'] == false &&
                previous?['revision'] == remote['revision'] &&
                latest?['playback_id'] == previous?['playback']
            ? latest!
            : remote;
        for (final entry in entries.where(
          (e) => e['content_id'] == contentId && e['pending'] == true,
        )) {
          await PlaybackProgressStorage.instance.acknowledge(
            entry['version'] as String,
            canalId: channel,
          );
        }
        if (!SessionService.instance.isCurrent(revision)) return id;
        await _storeProtocol({
          ...state,
          'blocked': false,
          'revision': remote['revision'],
          'remote': remote,
          'opening': opening,
        }, channel);
        _disabled.remove('$revision:$channel:$contentId');
      } catch (_) {
        _disabled.add('$revision:$channel:$contentId');
      }
      return id;
    });
  }

  Future<bool> isProgressBlocked(
    String contentId,
    String? playbackId, {
    String? canalId,
  }) async {
    final revision = SessionService.instance.revision;
    final channel = canalId ?? CanalStore.instance.current?.id;
    try {
      final state = await _protocol(contentId, channel);
      return SessionService.instance.isCurrent(revision) &&
          state?['playback'] == playbackId &&
          (state?['blocked'] == true ||
              _disabled.contains('$revision:$channel:$contentId'));
    } catch (_) {
      return true;
    }
  }

  /// Preserva falhas de rede e distingue mídia indisponível informada pela API.
  Future<PlaybackSource> getPlaybackSource(
    String contentId, {
    String? episodeId,
    String quality = 'auto',
  }) async {
    final path = episodeId == null
        ? '/playback/$contentId/url'
        : '/playback/$contentId/episodes/$episodeId/url';

    try {
      final response = await _dio.post(path, data: {'quality': quality});
      return PlaybackSource.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map &&
          data['error'] is Map &&
          (data['error'] as Map)['code'] == 'PLAYBACK_UNAVAILABLE') {
        throw const PlaybackUnavailableException();
      }
      rethrow;
    }
  }

  Future<PlaybackProgress> getProgress(
    String contentId, {
    String? episodeId,
    String? playbackId,
  }) async {
    final revision = SessionService.instance.revision;
    final channel = CanalStore.instance.current?.id;
    void checkSession() {
      if (!SessionService.instance.isCurrent(revision)) {
        throw StateError('Sessão encerrada.');
      }
    }

    Future<Map<String, dynamic>?> local() async {
      try {
        final entries = await PlaybackProgressStorage.instance.read(
          canalId: channel,
        );
        checkSession();
        final entry = entries
            .where(
              (entry) =>
                  entry['content_id'] == contentId &&
                  (episodeId == null || entry['episode_id'] == episodeId),
            )
            .lastOrNull;
        if (entry?['pending'] == true) return entry;
        final cache = await PersonalDataStorage.instance.read(
          'progress_catalog',
          canalId: channel,
        );
        checkSession();
        if (cache.isEmpty) return entry;
        final snapshot = jsonDecode(cache.single);
        final rows =
            (snapshot is Map<String, dynamic>
                    ? snapshot['rows'] as List
                    : snapshot as List)
                .cast<Map<String, dynamic>>();
        final versions = snapshot is Map<String, dynamic>
            ? snapshot['versions'] as Map<String, dynamic>
            : <String, dynamic>{};
        if (entry != null && versions[contentId] != entry['version']) {
          return entry;
        }
        final row = rows
            .where((row) => (row['content'] as Map)['id'] == contentId)
            .firstOrNull;
        if (episodeId != null &&
            (row?['progress'] as Map?)?['episode_id'] != episodeId) {
          return entry;
        }
        if (row == null && entry == null) return null;
        return {
          if (row != null)
            ...(row['progress'] as Map<String, dynamic>)
          else
            'position_seconds': 0,
          if (row == null) 'completed': false,
          'version': entry?['version'] ?? 'remote-snapshot',
          'pending': false,
        };
      } catch (_) {
        checkSession();
        return null;
      }
    }

    final protocol = await _protocol(contentId, channel);
    checkSession();
    if (protocol?['blocked'] == true &&
        protocol?['remote'] is Map<String, dynamic>) {
      final remote = PlaybackProgress.fromJson(
        protocol!['remote'] as Map<String, dynamic>,
      );
      return episodeId == null || remote.episodeId == episodeId
          ? remote
          : const PlaybackProgress.empty();
    }
    if (playbackId != null &&
        protocol?['playback'] == playbackId &&
        protocol?['opening'] is Map<String, dynamic>) {
      final opening = PlaybackProgress.fromJson(
        protocol!['opening'] as Map<String, dynamic>,
      );
      return episodeId == null || opening.episodeId == episodeId
          ? opening
          : const PlaybackProgress.empty();
    }
    final before = await local();
    checkSession();
    if (before?['pending'] == true) return PlaybackProgress.fromJson(before!);
    try {
      final response = await _dio.get(
        '/progress/$contentId',
        options: Options(
          headers: {'X-Canal': ?channel},
          extra: {'skipCanal': true, 'sessionRevision': revision},
        ),
      );
      final remote = PlaybackProgress.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
      final after = await local();
      checkSession();
      if (after != null &&
          (after['pending'] == true ||
              after['version'] != before?['version'])) {
        return PlaybackProgress.fromJson(after);
      }
      if (episodeId != null && remote.episodeId != episodeId) {
        return after == null
            ? const PlaybackProgress.empty()
            : PlaybackProgress.fromJson(after);
      }
      return remote;
    } catch (_) {
      final after = await local();
      checkSession();
      if (after != null) return PlaybackProgress.fromJson(after);
      rethrow;
    }
  }

  Future<void> saveProgress({
    required String contentId,
    String? episodeId,
    required int positionSeconds,
    required bool completed,
    int? durationSeconds,
    int? sessionRevision,
    String? canalId,
    String? contentTitle,
    String? thumbnailUrl,
    String? playbackId,
  }) async {
    final revision = sessionRevision ?? SessionService.instance.revision;
    if (!SessionService.instance.isCurrent(revision)) return;
    final channel = canalId ?? CanalStore.instance.current?.id;
    final dio = _dio;
    final protocol = await _protocol(contentId, channel);
    if (!SessionService.instance.isCurrent(revision)) return;
    if (playbackId != null && protocol?['playback'] != playbackId) return;
    if (protocol?['blocked'] == true && protocol?['revision'] != null) return;
    Map<String, dynamic> entry;
    try {
      entry = await PlaybackProgressStorage.instance.save(
        contentId: contentId,
        episodeId: episodeId,
        positionSeconds: positionSeconds,
        completed: completed,
        durationSeconds: durationSeconds,
        canalId: channel,
        contentTitle: contentTitle,
        thumbnailUrl: thumbnailUrl,
        playbackId: playbackId,
      );
    } catch (_) {
      // Sem cópia durável, não consumir a atualização como se estivesse salva.
      return;
    }
    if (!SessionService.instance.isCurrent(revision)) return;
    _progressChanges.add(null);
    // A gravação local não espera requisições anteriores ou rede indisponível.
    return _saves.run(() async {
      if (!SessionService.instance.isCurrent(revision)) return;
      if (durationSeconds != null && durationSeconds > 0) {
        try {
          await PlaybackDurationStorage.record(
            canalId: channel,
            contentId: contentId,
            episodeId: episodeId,
            seconds: durationSeconds,
          );
        } catch (_) {
          // Falha no cache local não impede salvar a posição na API.
        }
      }
      await _sendProgress(entry, channel, revision, dio);
    });
  }

  /// Um único progresso remoto por conteúdo: a última intenção local vence,
  /// inclusive recuo ou troca de episódio. Outros canais aguardam sua seleção.
  Future<void> syncPendingProgress({String? canalId}) {
    final channel = canalId ?? CanalStore.instance.current?.id;
    if (channel == null) return Future.value();
    final revision = SessionService.instance.revision;
    final key = '$revision:$channel';
    final existing = _syncs[key];
    if (existing != null) return existing;
    final dio = _dio;
    final sync = _saves.run(() async {
      if (!SessionService.instance.isCurrent(revision)) return;
      if (!await AuthStorage.instance.hasToken()) return;
      if (!SessionService.instance.isCurrent(revision)) return;
      final entries = await PlaybackProgressStorage.instance.read(
        canalId: channel,
      );
      if (!SessionService.instance.isCurrent(revision)) return;
      final latest = <String, Map<String, dynamic>>{};
      for (final entry in entries) {
        latest.remove(entry['content_id']);
        latest[entry['content_id'] as String] = entry;
      }
      for (final entry in latest.values) {
        if (!SessionService.instance.isCurrent(revision)) return;
        final succeeded =
            entry['pending'] != true ||
            await _sendProgress(entry, channel, revision, dio);
        if (!succeeded) continue;
        if (!SessionService.instance.isCurrent(revision)) return;
        // Episódios anteriores permanecem como histórico local, sem voltar a
        // sobrescrever o episódio mais recente no servidor.
        for (final old in entries.where(
          (old) =>
              old['content_id'] == entry['content_id'] &&
              old['pending'] == true,
        )) {
          await PlaybackProgressStorage.instance.acknowledge(
            old['version'] as String,
            canalId: channel,
          );
          if (!SessionService.instance.isCurrent(revision)) return;
        }
      }
    });
    // Não deixa falhas de armazenamento escaparem de tentativas automáticas.
    final safe = sync.catchError((Object _) {});
    _syncs[key] = safe;
    unawaited(
      safe.then((_) {
        _syncs.remove(key);
      }),
    );
    return safe;
  }

  Future<bool> _sendProgress(
    Map<String, dynamic> entry,
    String? channel,
    int revision,
    Dio dio,
  ) async {
    if (!SessionService.instance.isCurrent(revision)) return false;
    try {
      final records = await PlaybackProgressStorage.instance.read(
        canalId: channel,
      );
      if (!SessionService.instance.isCurrent(revision)) return false;
      final current = records.where(
        (record) => record['content_id'] == entry['content_id'],
      );
      if (current.isEmpty ||
          current.last['version'] != entry['version'] ||
          current.last['pending'] != true) {
        return false;
      }
      final contentId = entry['content_id'] as String;
      var state = await _protocol(contentId, channel);
      if (!SessionService.instance.isCurrent(revision) ||
          state == null ||
          state['blocked'] == true ||
          state['revision'] is! int ||
          entry['playback_id'] != state['playback'] ||
          _disabled.contains('$revision:$channel:$contentId')) {
        return false;
      }
      final accepted = state['accepted'];
      if (accepted == entry['version']) {
        await PlaybackProgressStorage.instance.acknowledge(
          entry['version'] as String,
          canalId: channel,
        );
        return true;
      }
      if (state['operation'] == null) {
        state = {
          ...state,
          'operation': {
            'id': _operationId(),
            'base': state['revision'],
            'entry': entry,
          },
        };
        await _storeProtocol(
          state,
          channel,
        ); // payload/ID duráveis antes do HTTP
      }
      if (!SessionService.instance.isCurrent(revision)) return false;
      final operation = state['operation'] as Map;
      final sent = operation['entry'] as Map;
      final body = {
        'episode_id': sent['episode_id'],
        'position_seconds': sent['position_seconds'],
        'completed': sent['completed'],
        if (sent['duration_seconds'] != null)
          'duration_seconds': sent['duration_seconds'],
        'base_revision': operation['base'],
        'operation_id': operation['id'],
      };
      var acknowledged = false;
      try {
        final response = await dio.put(
          '/progress/$contentId',
          options: Options(
            headers: {'X-Canal': ?channel},
            extra: {'skipCanal': true, 'sessionRevision': revision},
          ),
          data: body,
        );
        if (!SessionService.instance.isCurrent(revision)) return false;
        final remote = _remote(response.data);
        if (remote == null ||
            remote['revision'] != (operation['base'] as int) + 1) {
          await _storeProtocol({...state, 'blocked': true}, channel);
          return false;
        }
        await _storeProtocol({
          ...state,
          'revision': remote['revision'],
          'operation': null,
          'accepted': sent['version'],
          'remote': remote,
        }, channel);
        await PlaybackProgressStorage.instance.acknowledge(
          sent['version'] as String,
          canalId: channel,
        );
        acknowledged = sent['version'] == entry['version'];
      } on DioException catch (error) {
        if (!SessionService.instance.isCurrent(revision)) return false;
        final code = error.response?.statusCode;
        final data = error.response?.data;
        if (code == 409 ||
            code == 428 ||
            (data is Map &&
                (data['error'] as Map?)?['code'] ==
                    'PROGRESS_OPERATION_MISMATCH')) {
          final remote = _remote(data);
          await _storeProtocol({
            ...state,
            'blocked': true,
            'operation': null,
            'remote': ?remote,
          }, channel);
          if (remote != null) {
            await PlaybackProgressStorage.instance.adoptRemote(
              contentId,
              remote,
              canalId: channel,
            );
          }
          _progressChanges.add(null);
        }
        if (code == 404 ||
            (code == 422 &&
                (data is! Map ||
                    (data['error'] as Map?)?['code'] !=
                        'PROGRESS_OPERATION_MISMATCH'))) {
          await _storeProtocol({...state, 'operation': null}, channel);
          await PlaybackProgressStorage.instance.acknowledge(
            sent['version'] as String,
            canalId: channel,
          );
        }
        return false;
      }
      _progressChanges.add(null);
      return acknowledged;
    } catch (_) {
      return false;
    }
  }
}
