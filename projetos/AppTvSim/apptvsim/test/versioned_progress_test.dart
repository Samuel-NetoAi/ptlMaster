import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:apptvsim/features/player/data/playback_progress_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contrato independente: revisão comparada, último recibo e resposta perdida.
/// Não usa internet nem substitui a prova HTTP de atomicidade do Laravel.
class VersionedAdapter implements HttpClientAdapter {
  Map<String, dynamic> remote = {
    'revision': 0,
    'position_seconds': 0,
    'completed': false,
    'episode_id': null,
  };
  final puts = <Map<String, dynamic>>[];
  String? lastId;
  String? lastBody;
  bool lose = false;
  bool offline = false;
  bool legacy = false;
  Completer<void>? gate;
  Completer<void>? started;

  void other(int position) {
    remote = {
      ...remote,
      'revision': (remote['revision'] as int) + 1,
      'position_seconds': position,
    };
    lastId = null;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    var status = 200;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    if (options.method == 'PUT') {
      final body = Map<String, dynamic>.from(options.data as Map);
      puts.add(body);
      if (body['operation_id'] == lastId && jsonEncode(body) == lastBody) {
        // Replay não incrementa revisão.
      } else if (body['base_revision'] != remote['revision']) {
        status = 409;
      } else {
        remote = {
          ...remote,
          ...body,
          'revision': (remote['revision'] as int) + 1,
        };
        lastId = body['operation_id'] as String;
        lastBody = jsonEncode(body);
      }
      final response = {
        'data': {'progress': Map<String, dynamic>.from(remote)},
        if (status == 409) 'error': {'code': 'PROGRESS_CONFLICT'},
      };
      if (started?.isCompleted == false) started!.complete();
      await gate?.future;
      if (lose && status == 200) {
        lose = false;
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      return ResponseBody.fromString(
        jsonEncode(response),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'progress': legacy ? {'position_seconds': 0} : remote,
        },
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
  late VersionedAdapter adapter;
  final repository = PlayerRepository.instance;
  Future<String> begin() =>
      repository.beginExplicitPlayback('title', canalId: 'lab');
  Future<void> save(String? playback, int position) => repository.saveProgress(
    contentId: 'title',
    episodeId: null,
    positionSeconds: position,
    durationSeconds: 600,
    completed: false,
    canalId: 'lab',
    playbackId: playback,
  );
  Future<void> sync() => repository.syncPendingProgress(canalId: 'lab');
  Future<Map<String, dynamic>> local() async =>
      (await PlaybackProgressStorage.instance.read(canalId: 'lab')).last;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthStorage.instance.saveTokens(
      accessToken: 'test',
      refreshToken: 'test',
      expiresIn: 3600,
      accountId: 'account',
      accountEmail: 'test@example.test',
      isAdmin: false,
    );
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    adapter = VersionedAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'resposta perdida: posição posterior não altera ID/base/payload da operação pendente',
    () async {
      final playback = await begin();
      adapter.lose = true;
      await save(playback, 100);
      await save(playback, 20);
      expect(adapter.puts[1], adapter.puts[0]);
      expect(adapter.remote['revision'], 1);
      expect((await local())['pending'], true);
      await sync();
      expect(adapter.remote['revision'], 2);
      expect(adapter.remote['position_seconds'], 20);
      expect((await local())['pending'], false);
    },
  );

  test(
    'resposta perdida + B: remoto prevalece, bloqueio durável e callback antigo não reativam',
    () async {
      final playback = await begin();
      adapter.lose = true;
      await save(playback, 100);
      adapter.other(300);
      await save(playback, 120);
      expect(adapter.puts[1], adapter.puts[0]);
      expect((await local())['position_seconds'], 300);
      await (await SharedPreferences.getInstance()).reload();
      await save(
        playback,
        150,
      ); // pausa, qualidade, renovação, autoplay: mesma identidade
      await sync();
      expect(adapter.puts, hasLength(2));
      final explicit = await begin();
      await save(playback, 999);
      expect(adapter.puts, hasLength(2));
      await save(explicit, 10);
      expect(adapter.remote['revision'], 3);
      expect(adapter.remote['position_seconds'], 10);
    },
  );

  test(
    'sem leitura válida e fila legada: reconexão não inventa revisão',
    () async {
      await save(null, 400);
      await sync();
      expect(adapter.puts, isEmpty);
      adapter.offline = true;
      final playback = await begin();
      await save(playback, 20);
      adapter.offline = false;
      await sync();
      await save(playback, 30);
      expect(adapter.puts, isEmpty);
      final explicit = await begin();
      await save(explicit, 10);
      expect(adapter.puts.single['position_seconds'], 10);
    },
  );

  test(
    'API sem revisão permite leitura, mas não recebe PUT legado de cliente novo',
    () async {
      adapter.legacy = true;
      final playback = await begin();
      await save(playback, 10);
      await sync();
      expect(adapter.puts, isEmpty);
    },
  );

  test(
    'gravação local durante HTTP não é confirmada pela resposta anterior',
    () async {
      final playback = await begin();
      adapter.started = Completer<void>();
      adapter.gate = Completer<void>();
      final first = save(playback, 100);
      await adapter.started!.future;
      final second = save(playback, 20);
      await (() async {
        while ((await local())['position_seconds'] != 20) {
          await Future<void>.delayed(Duration.zero);
        }
      })().timeout(const Duration(seconds: 2));
      expect((await local())['pending'], true);
      adapter.gate!.complete();
      await Future.wait([first, second]);
      expect(adapter.remote['position_seconds'], 20);
      expect(adapter.puts.map((p) => p['base_revision']), [0, 1]);
    },
  );
  test(
    'abertura explícita conserva retomada offline apenas com base remota inalterada',
    () async {
      final playback = await begin();
      adapter.offline = true;
      await save(playback, 80);
      adapter.offline = false;
      final next = await begin();
      // Usa o canal explícito do teste também na leitura da posição inicial.
      final state =
          jsonDecode(
                (await PersonalDataStorage.instance.read(
                  'progress_protocol_v1',
                  canalId: 'lab',
                )).single,
              )
              as Map;
      expect(state['playback'], next);
      expect(state['opening']['position_seconds'], 80);
      expect(adapter.puts, isEmpty);
      adapter.other(200);
      await begin();
      final updated =
          jsonDecode(
                (await PersonalDataStorage.instance.read(
                  'progress_protocol_v1',
                  canalId: 'lab',
                )).single,
              )
              as Map;
      expect(updated['opening']['position_seconds'], 200);
    },
  );
}
