import 'dart:convert';

import 'package:apptvsim/app/network/auth_interceptor.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simula o backend: 401 pra qualquer request sem o token novo, refresh
/// bem-sucedido (contabilizado), e 200 pra quem retenta com o token novo.
class _ScriptedAdapter implements HttpClientAdapter {
  int refreshCalls = 0;
  final Map<String, int> attemptsByPath = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      return _json(200, {
        'data': {
          'access_token': 'new-token',
          'refresh_token': 'new-refresh-token',
          'expires_in': 3600,
        },
      });
    }

    attemptsByPath.update(
      options.path,
      (count) => count + 1,
      ifAbsent: () => 1,
    );

    final authHeader = options.headers['Authorization'] as String?;
    if (authHeader == 'Bearer new-token') {
      return _json(200, {'data': 'ok:${options.path}'});
    }
    return _json(401, {
      'error': {'code': 'UNAUTHENTICATED', 'message': 'Token expirado'},
    });
  }

  @override
  void close({bool force = false}) {}

  ResponseBody _json(int status, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

/// Refresh token também expirado/inválido — todo request (inclusive
/// `/auth/refresh`) devolve 401. Simula o cenário do banco recriado /
/// sessão revogada no servidor.
class _FailingRefreshAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _json(401, {
      'error': {'code': 'UNAUTHENTICATED', 'message': 'Token expirado'},
    });
  }

  @override
  void close({bool force = false}) {}

  ResponseBody _json(int status, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

/// Refresh sempre "funciona" (200, token novo), mas qualquer requisição
/// continua voltando 401 mesmo com o token novo no header — simula um token
/// revogado por outro device entre o 401 original e o retry (a janela que
/// motivou o guard de retry único, achado de alta severidade da auditoria
/// de 2026-08-14).
class _AlwaysUnauthorizedAdapter implements HttpClientAdapter {
  int refreshCalls = 0;
  int requestCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      return _json(200, {
        'data': {
          'access_token': 'new-token',
          'refresh_token': 'new-refresh-token',
          'expires_in': 3600,
        },
      });
    }

    requestCalls++;
    return _json(401, {
      'error': {'code': 'UNAUTHENTICATED', 'message': 'Token expirado'},
    });
  }

  @override
  void close({bool force = false}) {}

  ResponseBody _json(int status, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

/// Mantém o access token expirado; permite recuperar o refresh sem reinstalar
/// o interceptor, para cobrir uma nova tentativa após a conexão voltar.
class _RecoverableRefreshAdapter extends _ScriptedAdapter {
  _RecoverableRefreshAdapter({
    this.status,
    this.failureType,
    this.malformed = false,
  });
  final int? status;
  final DioExceptionType? failureType;
  final bool malformed;
  bool recovered = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh' && !recovered) {
      refreshCalls++;
      // Mantém a tentativa em voo para que as chamadas concorrentes a compartilhem.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (failureType != null) {
        throw DioException(requestOptions: options, type: failureType!);
      }
      return _json(
        status ?? 200,
        malformed
            ? {
                'data': {'access_token': ''},
              }
            : {
                'error': {'code': 'TEMPORARY_ERROR'},
              },
      );
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _HeaderCaptureAdapter implements HttpClientAdapter {
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      jsonEncode({'data': <Object>[]}),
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

  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CanalStore.instance.clear();

    final store = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async {
          switch (call.method) {
            case 'write':
              store[call.arguments['key'] as String] =
                  call.arguments['value'] as String;
              return null;
            case 'read':
              return store[call.arguments['key'] as String];
            case 'delete':
              store.remove(call.arguments['key'] as String);
              return null;
            case 'deleteAll':
              store.clear();
              return null;
            case 'readAll':
              return store;
            case 'containsKey':
              return store.containsKey(call.arguments['key'] as String);
            default:
              return null;
          }
        });

    await AuthStorage.instance.saveTokens(
      accessToken: 'old-token',
      refreshToken: 'refresh-token',
      expiresIn: 3600,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test('401s concorrentes coalescem num único refresh e todas as requisições '
      'são retentadas com sucesso', () async {
    await AuthStorage.instance.saveTokens(
      accessToken: 'old-token',
      refreshToken: 'refresh-token',
      expiresIn: 3600,
      isAdmin: true,
      adminRole: 'editor',
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    final adapter = _ScriptedAdapter();
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(AuthInterceptor(dio: dio));

    final results = await Future.wait([
      dio.get<dynamic>('/a'),
      dio.get<dynamic>('/b'),
      dio.get<dynamic>('/c'),
    ]);

    expect(results.every((r) => r.statusCode == 200), isTrue);
    expect(adapter.refreshCalls, 1);
    expect(adapter.attemptsByPath, {'/a': 2, '/b': 2, '/c': 2});

    final newToken = await AuthStorage.instance.getAccessToken();
    expect(newToken, 'new-token');
    expect(await AuthStorage.instance.isAdmin(), isTrue);
    expect(await AuthStorage.instance.getAdminRole(), 'editor');
  });

  test(
    'requisição pública pode ignorar autenticação e contexto de canal',
    () async {
      await CanalStore.instance.select(
        const Canal(
          id: 'partner-fallback-id',
          slug: 'str6aming',
          name: 'STR6AMING',
          logoUrl: 'asset:logo.png',
          headerLogoUrl: null,
          color: '#C03AF3',
          tagline: null,
          displayOrder: 3,
        ),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
      final adapter = _HeaderCaptureAdapter();
      dio.httpClientAdapter = adapter;
      dio.interceptors.add(AuthInterceptor(dio: dio));

      await dio.get<dynamic>(
        '/canais',
        options: Options(extra: const {'skipAuth': true, 'skipCanal': true}),
      );

      expect(adapter.request?.headers['Authorization'], isNull);
      expect(adapter.request?.headers['X-Canal'], isNull);
    },
  );

  test('401 no login não tenta refresh nem repete a requisição', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    final adapter = _ScriptedAdapter();
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(AuthInterceptor(dio: dio));

    await expectLater(
      dio.post<dynamic>(
        '/auth/login',
        data: const {'email': 'user@test.com', 'password': 'senha-errada'},
        options: Options(extra: const {'skipAuth': true}),
      ),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'statusCode',
          401,
        ),
      ),
    );

    expect(adapter.refreshCalls, 0);
    expect(adapter.attemptsByPath['/auth/login'], 1);
  });

  test('refresh falho (sessão realmente expirada) limpa canal e '
      'autenticação junto do token, não só o token', () async {
    await CanalStore.instance.select(
      const Canal(
        id: 'canal-1',
        slug: 'tv-sim-brasil',
        name: 'TV Sim Brasil',
        logoUrl: 'asset:logo.png',
        headerLogoUrl: null,
        color: '#17C984',
        tagline: null,
        displayOrder: 1,
      ),
    );
    AppRouter.authNotifier.setAuthenticated(true);

    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    dio.httpClientAdapter = _FailingRefreshAdapter();
    dio.interceptors.add(AuthInterceptor(dio: dio));

    await dio
        .get<dynamic>('/a')
        .catchError(
          (_) => Response(requestOptions: RequestOptions(path: '/a')),
        );

    expect(await AuthStorage.instance.getAccessToken(), isNull);
    expect(
      CanalStore.instance.current,
      isNull,
      reason:
          'logout forçado por refresh falho precisa limpar o canal '
          'selecionado, igual ao logout normal (UserSettingsRepository)',
    );
    expect(AppRouter.authNotifier.isAuthenticated, isFalse);
  });

  test('retry pós-refresh que volta 401 de novo não reentra num novo ciclo de '
      'refresh — só tenta refresh uma vez por requisição original', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    final adapter = _AlwaysUnauthorizedAdapter();
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(AuthInterceptor(dio: dio));

    await expectLater(
      dio.get<dynamic>('/a'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'statusCode',
          401,
        ),
      ),
    );

    expect(
      adapter.refreshCalls,
      1,
      reason:
          'sem o guard de retry único, o retry pós-refresh reentraria no '
          'mesmo onError e disparia um segundo ciclo de refresh',
    );
    expect(adapter.requestCalls, 2, reason: 'tentativa original + 1 retry');
  });

  test(
    '401 em canal parceiro dispara o mesmo logout forçado que a TV Sim Brasil '
    '(login é exigido em todo canal, sem caso especial)',
    () async {
      const partner = Canal(
        id: 'partner-1',
        slug: 'str6aming',
        name: 'STR6AMING',
        logoUrl: 'asset:logo.png',
        headerLogoUrl: null,
        color: '#C03AF3',
        tagline: null,
        displayOrder: 2,
      );
      await CanalStore.instance.select(partner);
      AppRouter.authNotifier.setAuthenticated(true);

      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
      dio.httpClientAdapter = _FailingRefreshAdapter();
      dio.interceptors.add(AuthInterceptor(dio: dio));

      await dio
          .get<dynamic>('/catalog')
          .catchError(
            (_) => Response(requestOptions: RequestOptions(path: '/catalog')),
          );

      expect(await AuthStorage.instance.getAccessToken(), isNull);
      expect(CanalStore.instance.current, isNull);
      expect(AppRouter.authNotifier.isAuthenticated, isFalse);
    },
  );
  for (final status in [400, 408, 422, 429, 500, 502, 503, 504]) {
    test(
      'refresh HTTP $status preserva sessão e permite recuperar depois',
      () async {
        await _expectTemporaryFailureRecovery(
          _RecoverableRefreshAdapter(status: status),
        );
      },
    );
  }

  for (final type in [
    DioExceptionType.connectionError,
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.cancel,
    DioExceptionType.badCertificate,
  ]) {
    test('refresh $type preserva sessão e permite recuperar depois', () async {
      await _expectTemporaryFailureRecovery(
        _RecoverableRefreshAdapter(failureType: type),
      );
    });
  }

  test('resposta de refresh inválida não apaga sessão', () async {
    await _expectTemporaryFailureRecovery(
      _RecoverableRefreshAdapter(malformed: true),
    );
  });

  test('refresh rejeitado por conta suspensa encerra sessão', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    dio.httpClientAdapter = _RecoverableRefreshAdapter(status: 403);
    dio.interceptors.add(AuthInterceptor(dio: dio));
    await expectLater(dio.get<dynamic>('/a'), throwsA(isA<DioException>()));
    expect(await AuthStorage.instance.getAccessToken(), isNull);
    expect(await AuthStorage.instance.getRefreshToken(), isNull);
    expect(await AuthStorage.instance.hasToken(), isFalse);
  });
}

Future<void> _expectTemporaryFailureRecovery(
  _RecoverableRefreshAdapter adapter,
) async {
  const canal = Canal(
    id: 'canal-1',
    slug: 'tv-sim-brasil',
    name: 'TV Sim Brasil',
    logoUrl: '',
    headerLogoUrl: null,
    color: '#17C984',
    tagline: null,
    displayOrder: 1,
  );
  await CanalStore.instance.select(canal);
  // Aguarda a leitura inicial de prefs antes de fixar a sessão deste cenário.
  while (AppRouter.authNotifier.isLoading) {
    await Future<void>.delayed(Duration.zero);
  }
  AppRouter.authNotifier.setAuthenticated(true);
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
  addTearDown(() => dio.close(force: true));
  dio.httpClientAdapter = adapter;
  dio.interceptors.add(AuthInterceptor(dio: dio));
  Future<void> expectFailure(String path) async {
    await expectLater(
      dio.get<dynamic>(path).timeout(const Duration(seconds: 3)),
      throwsA(isA<DioException>()),
    );
  }

  await Future.wait([
    expectFailure('/a'),
    expectFailure('/b'),
    expectFailure('/c'),
  ]);
  expect(adapter.refreshCalls, 1);
  expect(adapter.attemptsByPath, {'/a': 1, '/b': 1, '/c': 1});
  expect(await AuthStorage.instance.getAccessToken(), 'old-token');
  expect(await AuthStorage.instance.getRefreshToken(), 'refresh-token');
  expect(await AuthStorage.instance.hasToken(), isTrue);
  expect(CanalStore.instance.current?.id, canal.id);
  expect(AppRouter.authNotifier.isAuthenticated, isTrue);
  adapter.recovered = true;
  final response = await dio.get<dynamic>('/recovered');
  expect(response.statusCode, 200);
  expect(adapter.refreshCalls, 2);
  expect(adapter.attemptsByPath['/recovered'], 2);
  expect(await AuthStorage.instance.getAccessToken(), 'new-token');
  expect(await AuthStorage.instance.getRefreshToken(), 'refresh-token');
  expect(CanalStore.instance.current?.id, canal.id);
}
