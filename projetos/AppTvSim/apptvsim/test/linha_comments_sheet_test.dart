import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/linha/presentation/widgets/linha_comments_sheet.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mesmo padrão de `community_repository_test.dart`: adapter roteado por
/// (método, caminho), simulando o `LinhaCommentController` sem precisar de
/// rede real.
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

Map<String, dynamic> _commentJson({
  required String id,
  required String body,
  required bool canDelete,
  int likesCount = 0,
  bool userLiked = false,
}) => {
  'id': id,
  'body': body,
  'is_deleted': false,
  'parent_comment_id': null,
  'created_at': '2026-07-15T10:00:00Z',
  'likes_count': likesCount,
  'user_liked': userLiked,
  'replies_count': 0,
  'can_delete': canDelete,
  'author': {'id': 'u1', 'name': 'Jerusa', 'avatar_url': null},
  'replies': <dynamic>[],
};

Future<void> _pumpSheet(
  WidgetTester tester, {
  required List<int> deltas,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: LinhaCommentsSheet(
          postId: 'p1',
          onCommentsCountChanged: deltas.add,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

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

  testWidgets('lista vazia mostra "Seja o primeiro a comentar."', (
    tester,
  ) async {
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/p1/comments': (_) => _json({
        'data': <dynamic>[],
        'meta': {'total': 0},
      }, 200),
    });

    await _pumpSheet(tester, deltas: []);

    expect(find.text('Seja o primeiro a comentar.'), findsOneWidget);
  });

  testWidgets('curtir um comentário alterna o ícone e a contagem', (
    tester,
  ) async {
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/p1/comments': (_) => _json({
        'data': [_commentJson(id: 'c1', body: 'Legal!', canDelete: false)],
        'meta': {'total': 1},
      }, 200),
      'POST /linha/comments/c1/like': (_) => _json({
        'data': {'comment_id': 'c1', 'liked': true, 'likes_count': 1},
      }, 200),
    });

    await _pumpSheet(tester, deltas: []);
    expect(find.text('Legal!'), findsOneWidget);
    expect(find.text('Curtir'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('enviar um comentário limpa o campo e avisa o delta +1', (
    tester,
  ) async {
    final deltas = <int>[];
    var createCalled = false;
    // GET reflete o estado atual (vazio, depois com o comentário recém
    // criado) — o sheet recarrega a lista do servidor após postar, em vez
    // de só inserir localmente.
    var serverComments = <Map<String, dynamic>>[];
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/p1/comments': (_) => _json({
        'data': serverComments,
        'meta': {'total': serverComments.length},
      }, 200),
      'POST /linha/p1/comments': (options) {
        createCalled = true;
        expect((options.data as Map)['body'], 'Muito bom esse post');
        final created = _commentJson(
          id: 'c9',
          body: 'Muito bom esse post',
          canDelete: true,
        );
        serverComments = [created];
        return _json({'data': created}, 201);
      },
    });

    await _pumpSheet(tester, deltas: deltas);

    await tester.enterText(find.byType(TextField), 'Muito bom esse post');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(createCalled, isTrue);
    expect(deltas, [1]);
    expect(find.text('Muito bom esse post'), findsOneWidget);
  });

  testWidgets('apagar o próprio comentário remove da lista e avisa delta -1', (
    tester,
  ) async {
    final deltas = <int>[];
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/p1/comments': (_) => _json({
        'data': [_commentJson(id: 'c1', body: 'Vou apagar', canDelete: true)],
        'meta': {'total': 1},
      }, 200),
      'DELETE /linha/comments/c1': (_) => _json({
        'data': {'comment_id': 'c1', 'deleted': true},
      }, 200),
    });

    await _pumpSheet(tester, deltas: deltas);
    expect(find.text('Vou apagar'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Apagar comentário?'), findsOneWidget);
    // Confirma no diálogo.
    await tester.tap(find.widgetWithText(TextButton, 'Apagar'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Vou apagar'), findsNothing);
    expect(deltas, [-1]);
  });

  testWidgets('denunciar comentário de terceiro mostra confirmação', (
    tester,
  ) async {
    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/p1/comments': (_) => _json({
        'data': [
          _commentJson(id: 'c1', body: 'Comentário alheio', canDelete: false),
        ],
        'meta': {'total': 1},
      }, 200),
      'POST /linha/comments/c1/report': (options) {
        expect((options.data as Map)['reason'], 'spam');
        return _json({
          'data': {'comment_id': 'c1', 'reported': true},
        }, 200);
      },
    });

    await _pumpSheet(tester, deltas: []);
    expect(find.text('Denunciar'), findsOneWidget);

    await tester.tap(find.text('Denunciar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Comentário denunciado. Vamos analisar.'), findsOneWidget);
  });
}
