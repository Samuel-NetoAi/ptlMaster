import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/watchlist_storage.dart';
import 'package:apptvsim/features/home/data/watchlist_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simula `/content/{id}` respondendo com sucesso após um atraso fixo —
/// serve pra medir se N buscas rodam em paralelo (~1x o atraso) ou em
/// série (~Nx o atraso), sem depender de rede real.
class _DelayedContentAdapter implements HttpClientAdapter {
  _DelayedContentAdapter(this.delay);

  final Duration delay;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await Future.delayed(delay);
    final id = options.path.split('/').last;
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'id': id,
          'title': 'Título $id',
          'type': 'movie',
          'synopsis': 'Sinopse $id',
          'release_year': 2025,
          'is_premium': false,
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
    // Sem 'auth_has_token' → hasToken() é false → getWatchlist vai direto
    // pro caminho local (_getLocalWatchlist), que é o alvo deste teste.
    SharedPreferences.setMockInitialValues({});
    // AuthInterceptor.onRequest lê o secure storage em toda chamada; sem
    // mock, o MethodChannel lança MissingPluginException no teste.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  test('getWatchlist busca os detalhes dos itens salvos em paralelo, '
      'não sequencialmente', () async {
    ApiClient.instance.dio.httpClientAdapter = _DelayedContentAdapter(
      const Duration(milliseconds: 150),
    );

    await WatchlistStorage.instance.saveIds(['x1', 'x2', 'x3']);
    final stopwatch = Stopwatch()..start();
    final result = await WatchlistRepository.instance.getWatchlist();
    stopwatch.stop();

    expect(result.length, 3);
    // 3 buscas sequenciais levariam ~450ms; em paralelo ficam perto dos
    // 150ms de uma única busca. 300ms é uma margem folgada entre os dois.
    expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 300)));
  });
}
