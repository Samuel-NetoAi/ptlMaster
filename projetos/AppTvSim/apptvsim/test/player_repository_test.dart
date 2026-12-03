import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:apptvsim/features/player/data/models/playback_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Adapter que sempre falha, simulando queda de rede / API fora do ar —
/// sem depender de acesso real à internet.
class _FailingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    throw Exception('simulated network failure');
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    ApiClient.init();
    // Test playback routing independently of device credential storage.
    ApiClient.instance.dio.interceptors.clear();
  });

  test('selected episode determines both request and returned video', () async {
    final requests = <String>[];
    ApiClient.instance.dio.httpClientAdapter = _EpisodeAdapter(requests);
    for (final episode in ['ep-1', 'ep-2']) {
      final source = await PlayerRepository.instance.getPlaybackSource(
        'program',
        episodeId: episode,
      );
      expect(source.streamUrl, 'https://media.example/$episode.m3u8');
    }
    expect(requests, [
      '/playback/program/episodes/ep-1/url',
      '/playback/program/episodes/ep-2/url',
    ]);
  });

  for (final episode in [null, 'ep-unavailable']) {
    test(
      'indisponibilidade de mídia $episode usa mensagem específica sem fallback',
      () async {
        ApiClient.instance.dio.httpClientAdapter = _UnavailableAdapter();
        await expectLater(
          PlayerRepository.instance.getPlaybackSource(
            'content',
            episodeId: episode,
          ),
          throwsA(
            isA<PlaybackUnavailableException>().having(
              (error) => error.message,
              'mensagem',
              'Este conteúdo está temporariamente indisponível.',
            ),
          ),
        );
      },
    );
  }

  test('getPlaybackSource propaga o erro em vez de cair silenciosamente '
      'no fallback de vídeo público', () async {
    ApiClient.instance.dio.httpClientAdapter = _FailingAdapter();

    await expectLater(
      PlayerRepository.instance.getPlaybackSource('any-content-id'),
      throwsA(anything),
    );
  });
}

class _EpisodeAdapter implements HttpClientAdapter {
  _EpisodeAdapter(this.requests);
  final List<String> requests;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.path);
    final episode = options.path.split('/')[4];
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'stream_url': 'https://media.example/$episode.m3u8',
          'expires_at': '2030-01-01T00:00:00Z',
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

class _UnavailableAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'error': {
        'code': 'PLAYBACK_UNAVAILABLE',
        'message': 'Detalhe interno não exibido',
      },
    }),
    503,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
  @override
  void close({bool force = false}) {}
}
