import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/home/data/progress_repository.dart';
import 'package:apptvsim/features/home/data/models/progress_history_failure.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:apptvsim/features/player/data/playback_progress_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Adapter implements HttpClientAdapter {
  int getStatus = 200;
  bool empty = false;
  String? episodeId;
  Completer<void>? gate;
  final started = Completer<void>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    final status = options.method == 'GET' ? getStatus : 200;
    if (options.method == 'GET') {
      if (!started.isCompleted) started.complete();
      await gate?.future;
    }
    final progress = {
      'episode_id': episodeId,
      'position_seconds': 450,
      'completed': false,
      'duration_seconds': 600,
    };
    return ResponseBody.fromString(
      jsonEncode({
        'data': options.path == '/progress'
            ? (empty
                  ? []
                  : [
                      {
                        'content': {
                          'id': 'film',
                          'title': 'Filme',
                          'thumbnail_url': '',
                        },
                        'progress': progress,
                      },
                    ])
            : progress,
      }),
      status,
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
  Future<void> login(String id) => AuthStorage.instance.saveTokens(
    accessToken: id,
    refreshToken: id,
    expiresIn: 3600,
    accountId: id,
    accountEmail: '$id@example.com',
    isAdmin: false,
  );
  Future<void> local(int position) async {
    await PlaybackProgressStorage.instance.save(
      contentId: 'film',
      contentTitle: 'Filme',
      positionSeconds: position,
      completed: false,
      durationSeconds: 600,
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await CanalStore.instance.clear();
    await login('A');
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    adapter = _Adapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'posição pendente local prevalece sobre remoto inclusive recuo',
    () async {
      await local(20);
      final progress = await PlayerRepository.instance.getProgress('film');
      expect(progress.positionSeconds, 20);
      expect(progress.resumePositionSeconds, 10);
      expect(
        (await ProgressRepository.instance.getContinueWatching())
            .single
            .positionSeconds,
        20,
      );
    },
  );

  test(
    'posição confirmada antiga não mascara progresso remoto mais novo',
    () async {
      await local(20);
      final entry = (await PlaybackProgressStorage.instance.read()).single;
      await PlaybackProgressStorage.instance.acknowledge(entry['version']);
      expect(
        (await PlayerRepository.instance.getProgress('film')).positionSeconds,
        450,
      );
      expect(
        (await ProgressRepository.instance.getContinueWatching())
            .single
            .positionSeconds,
        450,
      );
    },
  );

  test(
    'falha no player usa posição local mesmo confirmada, sem ela propaga erro',
    () async {
      await local(120);
      adapter.getStatus = 503;
      expect(
        (await PlayerRepository.instance.getProgress('film')).positionSeconds,
        120,
      );
      await expectLater(
        PlayerRepository.instance.getProgress('other'),
        throwsA(isA<DioException>()),
      );
    },
  );

  test('histórico realmente vazio difere de falha sem cache', () async {
    adapter.empty = true;
    expect(await ProgressRepository.instance.getContinueWatching(), isEmpty);
    adapter.getStatus = 503;
    await expectLater(
      ProgressRepository.instance.getContinueWatching(),
      throwsA(
        isA<ProgressHistoryFailure>().having(
          (e) => e.cachedEntries,
          'cache',
          isEmpty,
        ),
      ),
    );
  });

  test(
    'falha do histórico preserva snapshot persistido e avisa indisponibilidade',
    () async {
      await ProgressRepository.instance.getContinueWatching();
      await (await SharedPreferences.getInstance()).reload();
      adapter.getStatus = 503;
      await expectLater(
        ProgressRepository.instance.getContinueWatching(),
        throwsA(
          isA<ProgressHistoryFailure>().having(
            (e) => e.cachedEntries.single.positionSeconds,
            'posição',
            450,
          ),
        ),
      );
    },
  );

  test('diário monta card sem snapshot e não vaza para B', () async {
    await local(90);
    adapter.getStatus = 503;
    await expectLater(
      ProgressRepository.instance.getContinueWatching(),
      throwsA(
        isA<ProgressHistoryFailure>().having(
          (e) => e.cachedEntries.single.title,
          'título',
          'Filme',
        ),
      ),
    );
    await SessionService.instance.endSession();
    await login('B');
    await expectLater(
      ProgressRepository.instance.getContinueWatching(),
      throwsA(
        isA<ProgressHistoryFailure>().having(
          (e) => e.cachedEntries,
          'cache B',
          isEmpty,
        ),
      ),
    );
    await expectLater(
      PlayerRepository.instance.getProgress('film'),
      throwsA(isA<DioException>()),
    );
  });

  test(
    'resposta antiga de leitura não substitui posição gravada durante request',
    () async {
      adapter.gate = Completer<void>();
      final read = PlayerRepository.instance.getProgress('film');
      await adapter.started.future;
      await PlayerRepository.instance.saveProgress(
        contentId: 'film',
        positionSeconds: 20,
        completed: false,
        contentTitle: 'Filme',
      );
      adapter.gate!.complete();
      expect((await read).positionSeconds, 20);
    },
  );

  test(
    'resposta de histórico antiga não substitui recuo confirmado durante request',
    () async {
      adapter.gate = Completer<void>();
      final read = ProgressRepository.instance.getContinueWatching();
      await adapter.started.future;
      await PlayerRepository.instance.saveProgress(
        contentId: 'film',
        positionSeconds: 20,
        completed: false,
        contentTitle: 'Filme',
      );
      adapter.gate!.complete();
      expect((await read).single.positionSeconds, 20);
    },
  );

  test('leitura atrasada de A é descartada após login B', () async {
    adapter.gate = Completer<void>();
    final read = expectLater(
      ProgressRepository.instance.getContinueWatching(),
      throwsA(isA<StateError>()),
    );
    await adapter.started.future;
    await SessionService.instance.endSession();
    await login('B');
    adapter.gate!.complete();
    await read;
  });
  test(
    'player usa snapshot remoto salvo quando ainda não há diário local',
    () async {
      await ProgressRepository.instance.getContinueWatching();
      adapter.getStatus = 503;
      expect(
        (await PlayerRepository.instance.getProgress('film')).positionSeconds,
        450,
      );
    },
  );

  test('resposta de player de A é descartada após login B', () async {
    adapter.gate = Completer<void>();
    final read = expectLater(
      PlayerRepository.instance.getProgress('film'),
      throwsA(isA<StateError>()),
    );
    await adapter.started.future;
    await SessionService.instance.endSession();
    await login('B');
    adapter.gate!.complete();
    await read;
  });
  test(
    'confirmar mesma versão durante leitura não restaura posição remota anterior',
    () async {
      await local(20);
      final entry = (await PlaybackProgressStorage.instance.read()).single;
      adapter.gate = Completer<void>();
      final read = ProgressRepository.instance.getContinueWatching();
      await adapter.started.future;
      await PlaybackProgressStorage.instance.acknowledge(entry['version']);
      adapter.gate!.complete();
      expect((await read).single.positionSeconds, 20);
    },
  );
  test(
    'cache remoto mais recente prevalece sobre diário antigo confirmado também offline',
    () async {
      await local(20);
      final entry = (await PlaybackProgressStorage.instance.read()).single;
      await PlaybackProgressStorage.instance.acknowledge(entry['version']);
      expect(
        (await ProgressRepository.instance.getContinueWatching())
            .single
            .positionSeconds,
        450,
      );
      adapter.getStatus = 503;
      expect(
        (await PlayerRepository.instance.getProgress('film')).positionSeconds,
        450,
      );
      await expectLater(
        ProgressRepository.instance.getContinueWatching(),
        throwsA(
          isA<ProgressHistoryFailure>().having(
            (e) => e.cachedEntries.single.positionSeconds,
            'cache recente',
            450,
          ),
        ),
      );
    },
  );
  test(
    'A → B → A retoma episódio escolhido mesmo quando remoto só guarda B',
    () async {
      for (final (episode, position) in [('ep1', 120), ('ep2', 50)]) {
        final entry = await PlaybackProgressStorage.instance.save(
          contentId: 'film',
          episodeId: episode,
          positionSeconds: position,
          completed: false,
        );
        await PlaybackProgressStorage.instance.acknowledge(entry['version']);
      }
      adapter.episodeId = 'ep2';
      final first = await PlayerRepository.instance.getProgress(
        'film',
        episodeId: 'ep1',
      );
      expect(first.episodeId, 'ep1');
      expect(first.positionSeconds, 120);
      expect(first.resumePositionSeconds, 110);
      expect(
        (await PlayerRepository.instance.getProgress(
          'film',
          episodeId: 'ep2',
        )).positionSeconds,
        450,
      );
      expect(
        (await PlayerRepository.instance.getProgress(
          'film',
          episodeId: 'ep1',
        )).positionSeconds,
        120,
      );
      expect(
        (await PlayerRepository.instance.getProgress(
          'film',
          episodeId: 'ep3',
        )).positionSeconds,
        0,
      );
    },
  );

  test(
    'sem rede retoma posição do episódio escolhido, não a do último assistido',
    () async {
      await PlaybackProgressStorage.instance.save(
        contentId: 'film',
        episodeId: 'ep1',
        positionSeconds: 120,
        completed: false,
      );
      await PlaybackProgressStorage.instance.save(
        contentId: 'film',
        episodeId: 'ep2',
        positionSeconds: 50,
        completed: false,
      );
      adapter.getStatus = 503;
      final progress = await PlayerRepository.instance.getProgress(
        'film',
        episodeId: 'ep1',
      );
      expect(progress.positionSeconds, 120);
      expect(progress.episodeId, 'ep1');
    },
  );
}
