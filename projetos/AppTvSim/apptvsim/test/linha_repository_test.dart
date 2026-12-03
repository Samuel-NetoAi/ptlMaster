import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/linha/data/linha_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mesmo padrão de `community_repository_test.dart`: adapter roteado por
/// (método, caminho), simulando as respostas do `LinhaController` (TV-96)
/// sem precisar de rede real.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handlers);

  final Map<String, ResponseBody Function(RequestOptions options)> _handlers;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    final handler = _handlers[key];
    if (handler == null) {
      throw StateError('Sem script pra "$key" no teste.');
    }
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> data, int statusCode) =>
    ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // AuthInterceptor lê o token via flutter_secure_storage em toda
  // requisição — sem plugin real disponível em `flutter test`, mocka o
  // channel pra sempre devolver "sem token" em vez de MissingPluginException.
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureStorageChannel, (call) async {
        if (call.method == 'readAll') return <String, String>{};
        return null;
      });

  setUpAll(ApiClient.init);

  group('LinhaRepository.getFeed', () {
    test('faz parse de data/meta e repassa cursor/per_page na query', () async {
      RequestOptions? capturedRequest;
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /linha/feed': (options) {
          capturedRequest = options;
          return _json({
            'data': [
              {
                'id': 'p1',
                'author_name': 'Jerusa Drummond',
                'author_avatar_url': 'https://cdn.tvsimbrasil.com.br/a1.jpg',
                'body': 'Gravações do novo episódio fecharam agora!',
                'media_url': 'https://cdn.tvsimbrasil.com.br/m1.jpg',
                'media_type': 'image',
                'likes_count': 482,
                'user_liked': false,
                'created_at': '2026-07-14T10:00:00Z',
              },
              {
                'id': 'p2',
                'author_name': 'Voz Delas',
                'author_avatar_url': null,
                'body': 'Bastidores do papo de hoje.',
                'media_url': null,
                'media_type': null,
                'likes_count': 219,
                'user_liked': true,
                'created_at': '2026-07-14T08:00:00Z',
              },
            ],
            'meta': {'has_more': true, 'next_cursor': 'cursor-2'},
          }, 200);
        },
      });

      final page = await LinhaRepository.instance.getFeed(
        cursor: 'cursor-1',
        perPage: 2,
      );

      expect(capturedRequest?.queryParameters['per_page'], 2);
      expect(capturedRequest?.queryParameters['cursor'], 'cursor-1');

      expect(page.items, hasLength(2));
      expect(page.hasMore, isTrue);
      expect(page.nextCursor, 'cursor-2');

      final first = page.items.first;
      expect(first.authorName, 'Jerusa Drummond');
      expect(first.likesCount, 482);
      expect(first.userLiked, isFalse);
      expect(first.commentsCount, 0);

      final second = page.items[1];
      expect(second.authorAvatarUrl, isNull);
      expect(second.mediaUrl, isNull);
      expect(second.userLiked, isTrue);
    });

    test('feed vazio retorna lista vazia sem erro', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /linha/feed': (_) => _json({
          'data': <dynamic>[],
          'meta': {'has_more': false, 'next_cursor': null},
        }, 200),
      });

      final page = await LinhaRepository.instance.getFeed();
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
    });
  });

  group('LinhaRepository.toggleLike', () {
    test('retorna liked/likes_count da resposta do servidor', () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /linha/p1/like': (_) => _json({
          'data': {'post_id': 'p1', 'liked': true, 'likes_count': 483},
        }, 200),
      });

      final result = await LinhaRepository.instance.toggleLike('p1');
      expect(result.liked, isTrue);
      expect(result.likesCount, 483);
    });
  });
}
