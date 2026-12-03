import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Falha na primeira chamada a `/user/profile` (simula erro de backend) e
/// tem sucesso a partir da segunda — serve pra provar que
/// `ref.refresh(userSettingsProvider)` (botão "Tentar novamente") de fato
/// re-invoca `build()` no AsyncNotifierProvider novo, e não fica preso no
/// estado de erro antigo.
class _FlakyProfileAdapter implements HttpClientAdapter {
  int callCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    callCount++;
    if (callCount == 1) {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {'code': 'SERVER_ERROR', 'message': 'Falha simulada'},
        }),
        500,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'id': 'u1',
          'name': 'Usuária Teste',
          'email': 'teste@tvsim.com.br',
          'subscription_status': 'active',
        },
      }),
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

  setUpAll(ApiClient.init);

  setUp(() {
    SharedPreferences.setMockInitialValues({'auth_has_token': true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test('ref.refresh(userSettingsProvider) re-invoca build() e sai do estado '
      'de erro após uma falha inicial', () async {
    final adapter = _FlakyProfileAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;

    final container = ProviderContainer(retry: (retryCount, error) => null);
    addTearDown(container.dispose);

    await expectLater(
      container.read(userSettingsProvider.future),
      throwsA(anything),
    );
    expect(adapter.callCount, 1);

    final refreshed = await container.refresh(userSettingsProvider.future);

    expect(refreshed!.name, 'Usuária Teste');
    expect(adapter.callCount, 2);
    expect(container.read(userSettingsProvider).hasValue, isTrue);
  });
}
