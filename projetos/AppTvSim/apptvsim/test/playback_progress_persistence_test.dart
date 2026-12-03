import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:apptvsim/features/player/data/playback_progress_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Adapter implements HttpClientAdapter {
  int status = 503;
  final requests = <RequestOptions>[];
  Completer<void>? gate;
  final started = Completer<void>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    if (options.method == 'GET') {
      return ResponseBody.fromString(
        jsonEncode({
          'data': {
            'progress': {
              'revision': 0,
              'position_seconds': 0,
              'completed': false,
            },
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    requests.add(options);
    final responseStatus = status;
    if (!started.isCompleted) started.complete();
    await gate?.future;
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'progress': {'revision': (options.data['base_revision'] as int) + 1},
        },
      }),
      responseStatus,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Adapter adapter;
  final playbacks = <String, String>{};
  Future<void> login(String id) => AuthStorage.instance.saveTokens(
    accessToken: id,
    refreshToken: id,
    expiresIn: 3600,
    accountId: id,
    accountEmail: '$id@example.com',
    isAdmin: false,
  );
  Future<void> save(
    int position, {
    String? episode,
    bool completed = false,
    int? revision,
    String channel = 'one',
  }) async {
    final key = '${SessionService.instance.revision}:$channel';
    if (revision == null || SessionService.instance.isCurrent(revision)) {
      playbacks[key] ??= await PlayerRepository.instance.beginExplicitPlayback(
        'program',
        canalId: channel,
      );
    }
    return PlayerRepository.instance.saveProgress(
      contentId: 'program',
      episodeId: episode,
      positionSeconds: position,
      durationSeconds: 600,
      completed: completed,
      canalId: channel,
      sessionRevision: revision,
      playbackId: playbacks[key],
    );
  }

  Future<List<Map<String, dynamic>>> read([String channel = 'one']) =>
      PlaybackProgressStorage.instance.read(canalId: channel);

  setUp(() async {
    playbacks.clear();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await login('A');
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    adapter = _Adapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'falha de rede mantém posição e conclusão após recarregar preferências',
    () async {
      await save(590, episode: 'ep1', completed: true);
      await (await SharedPreferences.getInstance()).reload();
      final entry = (await read()).single;
      expect(entry['position_seconds'], 590);
      expect(entry['completed'], true);
      expect(entry['duration_seconds'], 600);
      expect(entry['pending'], true);
    },
  );

  test('episódios e canais mantêm posições independentes', () async {
    await save(120, episode: 'ep1');
    await save(40, episode: 'ep2');
    await save(90, channel: 'two');
    expect((await read()).map((e) => e['position_seconds']), [120, 40]);
    expect((await read('two')).single['position_seconds'], 90);
  });

  test(
    'logout preserva A, B não herda pendência e exclusão remove só A',
    () async {
      await save(120);
      await SessionService.instance.endSession();
      await login('B');
      expect(await read(), isEmpty);
      await save(30);
      await SessionService.instance.endSession();
      await login('A');
      expect((await read()).single['position_seconds'], 120);
      await SessionService.instance.endSession(deleteAccountData: true);
      await login('A');
      expect(await read(), isEmpty);
      await SessionService.instance.endSession();
      await login('B');
      expect((await read()).single['position_seconds'], 30);
    },
  );

  test(
    'sucesso confirma somente versão enviada e mantém cópia local',
    () async {
      adapter.status = 200;
      await save(120);
      expect((await read()).single['pending'], false);
      expect((await read()).single['position_seconds'], 120);
    },
  );

  test(
    'recuo é durável antes de resposta antiga e não é confirmado por ela',
    () async {
      adapter.gate = Completer<void>();
      adapter.status = 200;
      final first = save(120);
      await adapter.started.future;
      final second = save(20);
      await (() async {
        while ((await read()).single['position_seconds'] != 20) {
          await Future<void>.delayed(Duration.zero);
        }
      })().timeout(const Duration(seconds: 2));
      expect((await read()).single['pending'], true);
      adapter.status = 503;
      adapter.gate!.complete();
      await Future.wait([first, second]);
      final entry = (await read()).single;
      expect(entry['position_seconds'], 20);
      expect(entry['pending'], true);
      expect(adapter.requests.map((r) => r.data['position_seconds']), [
        120,
        20,
      ]);
    },
  );

  test(
    'fila antiga e callback de player antigo não enviam na conta B',
    () async {
      adapter.gate = Completer<void>();
      adapter.status = 200;
      final revision = SessionService.instance.revision;
      final first = save(120, revision: revision);
      await adapter.started.future;
      final second = save(20, revision: revision);
      await SessionService.instance.endSession();
      await login('B');
      adapter.gate!.complete();
      await Future.wait([first, second]);
      await save(99, revision: revision);
      expect(adapter.requests, hasLength(1));
      expect(await read(), isEmpty);
    },
  );
  test(
    'reconexão resolve operação incerta antes do último episódio, sem duplicar flush',
    () async {
      await save(120, episode: 'ep1');
      await save(240, episode: 'ep2');
      await save(20, episode: 'ep2');
      adapter.requests.clear();
      adapter.status = 200;
      final first = PlayerRepository.instance.syncPendingProgress(
        canalId: 'one',
      );
      final second = PlayerRepository.instance.syncPendingProgress(
        canalId: 'one',
      );
      expect(identical(first, second), true);
      await Future.wait([first, second]);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.headers['X-Canal'], 'one');
      expect(
        adapter.requests.single.data['episode_id'],
        'ep1',
        reason: 'retry mantém o payload da operação incerta',
      );
      expect((await read()).last['pending'], true);
      await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
      expect(adapter.requests.last.data['episode_id'], 'ep2');
      expect(adapter.requests.last.data['position_seconds'], 20);
      expect((await read()).every((entry) => entry['pending'] == false), true);
      await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
      expect(adapter.requests, hasLength(2));
    },
  );

  test('episódio antigo não sobrescreve episódio novo já confirmado', () async {
    await save(120, episode: 'ep1');
    adapter.status = 200;
    await save(30, episode: 'ep2');
    adapter.requests.clear();
    await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
    expect(adapter.requests.single.data['episode_id'], 'ep2');
    adapter.requests.clear();
    await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
    expect(adapter.requests, isEmpty);
    expect((await read()).every((entry) => entry['pending'] == false), true);
  });

  test(
    'falha na sincronização preserva pendência para próxima tentativa',
    () async {
      await save(120);
      await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
      expect((await read()).single['pending'], true);
      adapter.status = 200;
      await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
      expect((await read()).single['pending'], false);
    },
  );

  test('sincroniza somente conta e canal solicitados', () async {
    await save(120);
    await save(45, channel: 'two');
    await SessionService.instance.endSession();
    await login('B');
    adapter.requests.clear();
    adapter.status = 200;
    await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
    expect(adapter.requests, isEmpty);
    await SessionService.instance.endSession();
    await login('A');
    await PlayerRepository.instance.syncPendingProgress(canalId: 'two');
    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.single.headers['X-Canal'], 'two');
    expect((await read()).single['pending'], true);
    expect((await read('two')).single['pending'], false);
  });

  test('sem autenticação não reenvia dados de visitante', () async {
    await SessionService.instance.endSession();
    await save(15);
    adapter.requests.clear();
    await PlayerRepository.instance.syncPendingProgress(canalId: 'one');
    expect(adapter.requests, isEmpty);
  });
  test(
    'resposta de sincronização antiga não confirma recuo criado durante envio',
    () async {
      await save(120);
      adapter.requests.clear();
      adapter.status = 200;
      adapter.gate = Completer<void>();
      final sync = PlayerRepository.instance.syncPendingProgress(
        canalId: 'one',
      );
      await (() async {
        while (adapter.requests.isEmpty) {
          await Future<void>.delayed(Duration.zero);
        }
      })().timeout(const Duration(seconds: 2));
      final newer = save(20);
      await (() async {
        while ((await read()).single['position_seconds'] != 20) {
          await Future<void>.delayed(Duration.zero);
        }
      })().timeout(const Duration(seconds: 2));
      adapter.status = 503;
      adapter.gate!.complete();
      await Future.wait([sync, newer]);
      expect((await read()).single['position_seconds'], 20);
      expect((await read()).single['pending'], true);
      expect(
        adapter.requests.map((request) => request.data['position_seconds']),
        [120, 20],
      );
    },
  );

  test(
    'logout durante sincronização não confirma A nem toca dados de B',
    () async {
      await save(120);
      adapter.requests.clear();
      adapter.status = 200;
      adapter.gate = Completer<void>();
      final sync = PlayerRepository.instance.syncPendingProgress(
        canalId: 'one',
      );
      await (() async {
        while (adapter.requests.isEmpty) {
          await Future<void>.delayed(Duration.zero);
        }
      })().timeout(const Duration(seconds: 2));
      await SessionService.instance.endSession();
      await login('B');
      adapter.gate!.complete();
      await sync;
      expect(await read(), isEmpty);
      await SessionService.instance.endSession();
      await login('A');
      expect((await read()).single['pending'], true);
    },
  );
}
