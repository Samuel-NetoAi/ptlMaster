import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/features/auth/data/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailedLoginAdapter implements HttpClientAdapter {
  _FailedLoginAdapter(this.status);
  final int? status;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (status == null) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      '{}',
      status!,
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

  setUp(() {
    SharedPreferences.setMockInitialValues({});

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

    ApiClient.init();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test(
    'falha de rede só simula login com opt-in e API não produtiva',
    () async {
      ApiClient.instance.dio.httpClientAdapter = _FailedLoginAdapter(null);
      final login = AuthRepository.instance.login(
        email: 'teste@example.com',
        password: 'senha-de-teste',
      );
      const simulationEnabled =
          bool.fromEnvironment('ENABLE_OFFLINE_AUTH_TESTING') &&
          ApiConfig.isNonProductionApi;
      if (simulationEnabled) {
        await login;
        expect(
          await AuthStorage.instance.getAccessToken(),
          'debug-offline-token',
        );
        expect(await AuthStorage.instance.hasToken(), isTrue);
      } else {
        await expectLater(login, throwsA(isA<AuthException>()));
        expect(await AuthStorage.instance.getAccessToken(), isNull);
        expect(await AuthStorage.instance.getRefreshToken(), isNull);
        expect(await AuthStorage.instance.hasToken(), isFalse);
      }
    },
  );

  for (final status in [401, 422, 500]) {
    test('resposta HTTP $status nunca cria sessão fictícia', () async {
      ApiClient.instance.dio.httpClientAdapter = _FailedLoginAdapter(status);
      await expectLater(
        AuthRepository.instance.login(
          email: 'teste@example.com',
          password: 'senha-de-teste',
        ),
        throwsA(isA<AuthException>()),
      );
      expect(await AuthStorage.instance.getAccessToken(), isNull);
      expect(await AuthStorage.instance.hasToken(), isFalse);
    });
  }
}
