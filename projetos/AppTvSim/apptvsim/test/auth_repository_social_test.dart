import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/features/auth/data/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Devolve sempre a mesma resposta roteirizada, guardando a última request
/// pra inspecionar o que o AuthRepository de fato mandou.
class _ScriptedSocialAdapter implements HttpClientAdapter {
  _ScriptedSocialAdapter({required this.status, required this.body});

  final int status;
  final Map<String, dynamic> body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      jsonEncode(body),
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

  test('loginWithGoogle manda id_token, salva os tokens e retorna o e-mail '
      'canônico devolvido pelo backend', () async {
    final adapter = _ScriptedSocialAdapter(
      status: 201,
      body: {
        'data': {
          'access_token': 'social-access',
          'refresh_token': 'social-refresh',
          'token_type': 'Bearer',
          'expires_in': 3600,
          'expires_at': '2026-01-01T00:00:00Z',
          'user': {
            'id': 'uuid-1',
            'name': 'Novo Usuário',
            'email': 'novo@exemplo.com',
            'avatar_url': null,
            'subscription_status': 'inactive',
            'is_admin': false,
            'admin_role': null,
          },
        },
      },
    );
    ApiClient.instance.dio.httpClientAdapter = adapter;

    final email = await AuthRepository.instance.loginWithGoogle(
      idToken: 'fake-google-id-token',
    );

    expect(email, 'novo@exemplo.com');
    expect(adapter.lastRequest?.path, '/auth/social/google');
    final sentData = adapter.lastRequest?.data as Map<String, dynamic>?;
    expect(sentData?['id_token'], 'fake-google-id-token');
    expect(sentData?['device_name'], isNotEmpty);
    expect(await AuthStorage.instance.getAccessToken(), 'social-access');
  });

  test(
    'loginWithApple propaga a mensagem de erro do backend como AuthException',
    () async {
      final adapter = _ScriptedSocialAdapter(
        status: 422,
        body: {
          'error': {
            'code': 'SOCIAL_EMAIL_NOT_VERIFIED',
            'message': 'Não foi possível confirmar seu e-mail com o provedor.',
          },
        },
      );
      ApiClient.instance.dio.httpClientAdapter = adapter;

      await expectLater(
        () => AuthRepository.instance.loginWithApple(idToken: 'fake-id-token'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            'Não foi possível confirmar seu e-mail com o provedor.',
          ),
        ),
      );
      expect(adapter.lastRequest?.path, '/auth/social/apple');
    },
  );
}
