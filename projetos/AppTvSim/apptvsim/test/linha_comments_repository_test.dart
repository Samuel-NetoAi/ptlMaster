import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/linha/data/linha_comments_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mesmo padrão de `community_repository_test.dart`/`linha_repository_test.dart`:
/// adapter roteado por (método, caminho), simulando o `LinhaCommentController`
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

  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureStorageChannel, (call) async {
        if (call.method == 'readAll') return <String, String>{};
        return null;
      });

  setUpAll(ApiClient.init);

  test(
    'fetchComments faz parse de comentário raiz com resposta aninhada',
    () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /linha/p1/comments': (_) => _json({
          'data': [
            {
              'id': 'c1',
              'body': 'Comentário principal',
              'is_deleted': false,
              'parent_comment_id': null,
              'created_at': '2026-07-15T10:00:00Z',
              'likes_count': 2,
              'user_liked': false,
              'replies_count': 1,
              'can_delete': true,
              'author': {'id': 'u1', 'name': 'Jerusa', 'avatar_url': null},
              'replies': [
                {
                  'id': 'c2',
                  'body': 'Resposta',
                  'is_deleted': false,
                  'parent_comment_id': 'c1',
                  'created_at': '2026-07-15T10:05:00Z',
                  'likes_count': 0,
                  'user_liked': false,
                  'replies_count': 0,
                  'can_delete': false,
                  'author': {'id': 'u2', 'name': 'Samuel', 'avatar_url': null},
                  'replies': <dynamic>[],
                },
              ],
            },
          ],
          'meta': {'total': 1},
        }, 200),
      });

      final comments = await LinhaCommentsRepository.instance.fetchComments(
        'p1',
      );

      expect(comments, hasLength(1));
      expect(comments.single.body, 'Comentário principal');
      expect(comments.single.canDelete, isTrue);
      expect(comments.single.replies, hasLength(1));
      expect(comments.single.replies.single.body, 'Resposta');
    },
  );

  test(
    'fetchComments faz parse de comentário apagado como placeholder',
    () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /linha/p1/comments': (_) => _json({
          'data': [
            {
              'id': 'c1',
              'body': null,
              'is_deleted': true,
              'parent_comment_id': null,
              'created_at': '2026-07-15T10:00:00Z',
              'likes_count': 0,
              'user_liked': false,
              'replies_count': 0,
              'can_delete': false,
              'author': null,
              'replies': <dynamic>[],
            },
          ],
          'meta': {'total': 1},
        }, 200),
      });

      final comments = await LinhaCommentsRepository.instance.fetchComments(
        'p1',
      );

      expect(comments.single.isDeleted, isTrue);
      expect(comments.single.body, isNull);
      expect(comments.single.authorName, 'Usuário');
    },
  );

  test(
    'createComment envia body/parent_comment_id e retorna o comentário criado',
    () async {
      RequestOptions? captured;
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /linha/p1/comments': (options) {
          captured = options;
          return _json({
            'data': {
              'id': 'c3',
              'body': 'Novo comentário',
              'is_deleted': false,
              'parent_comment_id': null,
              'created_at': '2026-07-15T11:00:00Z',
              'likes_count': 0,
              'user_liked': false,
              'replies_count': 0,
              'can_delete': true,
              'author': {'id': 'u1', 'name': 'Jerusa', 'avatar_url': null},
              'replies': <dynamic>[],
            },
          }, 201);
        },
      });

      final comment = await LinhaCommentsRepository.instance.createComment(
        postId: 'p1',
        body: 'Novo comentário',
      );

      expect((captured?.data as Map)['body'], 'Novo comentário');
      expect(comment.id, 'c3');
      expect(comment.canDelete, isTrue);
    },
  );

  test(
    'toggleLike retorna liked/likes_count da resposta do servidor',
    () async {
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'POST /linha/comments/c1/like': (_) => _json({
          'data': {'comment_id': 'c1', 'liked': true, 'likes_count': 5},
        }, 200),
      });

      final result = await LinhaCommentsRepository.instance.toggleLike('c1');
      expect(result.liked, isTrue);
      expect(result.likesCount, 5);
    },
  );

  test('deleteComment chama o endpoint de exclusão', () async {
    var called = false;
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'DELETE /linha/comments/c1': (_) {
        called = true;
        return _json({
          'data': {'comment_id': 'c1', 'deleted': true},
        }, 200);
      },
    });

    await LinhaCommentsRepository.instance.deleteComment('c1');
    expect(called, isTrue);
  });

  test('reportComment envia o motivo escolhido', () async {
    RequestOptions? captured;
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'POST /linha/comments/c1/report': (options) {
        captured = options;
        return _json({
          'data': {'comment_id': 'c1', 'reported': true},
        }, 200);
      },
    });

    await LinhaCommentsRepository.instance.reportComment(
      commentId: 'c1',
      reason: 'spam',
    );

    expect((captured?.data as Map)['reason'], 'spam');
  });
}
