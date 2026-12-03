import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/shorts/data/short_favorites_repository.dart';
import 'package:apptvsim/features/shorts/data/short_favorites_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const channel = Canal(
  id: 'channel',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: 'asset:logo.png',
  headerLogoUrl: null,
  color: '#18C98B',
  tagline: null,
  displayOrder: 1,
);

class _Api implements HttpClientAdapter {
  int status = 503;
  final remote = <String>{};
  final unavailable = <String>{};
  final methods = <String>[];
  Completer<void>? getGate;
  Completer<void>? putGate;
  final getStarted = Completer<void>();
  final putStarted = Completer<void>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    methods.add(options.method);
    expect(options.headers['X-Canal'], 'channel');
    expect(options.extra['skipCanal'], true);
    final snapshot = remote.toList();
    if (options.method == 'GET') {
      if (!getStarted.isCompleted) getStarted.complete();
      await getGate?.future;
    } else if (options.method == 'PUT') {
      if (!putStarted.isCompleted) putStarted.complete();
      await putGate?.future;
    }
    if (status != 200) {
      return ResponseBody.fromString(
        '{}',
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    final id = options.path.split('/')[2];
    if (options.method == 'PUT' && unavailable.contains(id)) {
      return ResponseBody.fromString(
        '{}',
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'PUT') remote.add(id);
    if (options.method == 'DELETE') remote.remove(id);
    return ResponseBody.fromString(
      jsonEncode(
        options.method == 'GET'
            ? {
                'data': snapshot,
                'meta': {'favorites_version': 1},
              }
            : {
                'data': {'favorite': options.method == 'PUT'},
              },
      ),
      200,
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
  late _Api api;
  late ShortFavoritesRepository repo;
  final storage = ShortFavoritesStorage.instance;
  Future<void> login(String id) => AuthStorage.instance.saveTokens(
    accessToken: id,
    refreshToken: id,
    expiresIn: 3600,
    accountId: id,
    accountEmail: '$id@example.com',
    isAdmin: false,
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await login('A');
    await CanalStore.instance.select(channel);
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    api = _Api();
    repo = ShortFavoritesRepository(dio: Dio()..httpClientAdapter = api);
  });
  test(
    'offline mantém intenção; reconexão envia e reinstalação simulada recupera',
    () async {
      await repo.toggle('short-a');
      await repo.sync();
      expect(await storage.getIds(), {'short-a'});
      expect((await storage.read()).pending['short-a']!.value, true);
      api.status = 200;
      await repo.sync();
      expect(api.remote, {'short-a'});
      expect((await storage.read()).pending, isEmpty);
      await PersonalDataStorage.instance.clear('shorts');
      await repo.sync();
      expect(await storage.getIds(), {'short-a'});
    },
  );
  test(
    'remoção offline prevalece sobre leitura remota antiga e é reenviada',
    () async {
      api.status = 200;
      api.remote.add('short-a');
      await repo.sync();
      api.status = 503;
      await repo.toggle('short-a');
      await repo.sync();
      expect(await storage.getIds(), isEmpty);
      api.status = 200;
      await repo.sync();
      expect(api.remote, isEmpty);
      expect(await storage.getIds(), isEmpty);
      expect(api.methods, contains('DELETE'));
    },
  );
  test(
    'legado conhecido é importado uma vez sem ressuscitar remoção de outro aparelho',
    () async {
      await PersonalDataStorage.instance.update('shorts', (_) => ['legacy']);
      api.status = 200;
      await repo.sync();
      expect(api.remote, {'legacy'});
      api.remote.clear();
      await repo.sync();
      await repo.sync();
      expect(await storage.getIds(), isEmpty);
      expect(api.remote, isEmpty);
    },
  );
  test(
    'confirmação antiga não apaga desfavoritar ocorrido com PUT em voo',
    () async {
      api.status = 200;
      api.putGate = Completer<void>();
      await repo.toggle('short-a');
      await api.putStarted.future;
      await storage.toggle('short-a');
      api.putGate!.complete();
      await repo.sync();
      expect(api.remote, isEmpty);
      expect((await storage.read()).pending, isEmpty);
      expect(await storage.getIds(), isEmpty);
    },
  );
  test('short indisponível não impede enviar os outros favoritos', () async {
    await PersonalDataStorage.instance.update(
      'shorts',
      (_) => ['missing', 'good'],
    );
    api.status = 200;
    api.unavailable.add('missing');
    await repo.sync();
    expect(api.remote, {'good'});
    expect((await storage.read()).pending.keys, ['missing']);
  });
  test(
    'logout durante leitura remota não grava nem envia dados de A na conta B',
    () async {
      api.status = 200;
      api.remote.add('remote-a');
      api.getGate = Completer<void>();
      final running = repo.sync();
      await api.getStarted.future;
      await SessionService.instance.endSession();
      await login('B');
      await CanalStore.instance.select(channel);
      api.getGate!.complete();
      await running;
      expect(await storage.getIds(), isEmpty);
      expect(api.methods, ['GET']);
    },
  );
}
