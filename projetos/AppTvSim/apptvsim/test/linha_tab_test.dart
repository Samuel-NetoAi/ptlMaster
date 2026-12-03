import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/linha/presentation/pages/linha_tab.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mesmo padrão de `community_repository_test.dart`/`explore_tab_test.dart`:
/// adapter roteado por (método, caminho), simulando o `LinhaController`
/// (TV-96) sem precisar de rede real.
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

// p1 usa o prefixo `asset:` (mesmo dado real que o LinhaPostSeeder grava,
// já que não há CDN próprio pras "páginas oficiais" fake) — exercita o
// caminho de Image.asset. p2 fica com avatar/mídia nulos, exercitando o
// fallback de ícone, sem depender de rede em nenhum dos dois casos.
ResponseBody _feedResponse(_) => _json({
  'data': [
    {
      'id': 'p1',
      'author_name': 'Jerusa Drummond',
      'author_avatar_url': 'asset:assets/images/Capas-04.png',
      'body': 'Gravações do novo episódio fecharam agora!',
      'media_url': 'asset:assets/images/Capas-04.png',
      'media_type': 'image',
      'likes_count': 482,
      'user_liked': false,
      'created_at': '2026-07-14T10:00:00Z',
    },
    {
      'id': 'p2',
      'author_name': 'Voz Delas',
      'author_avatar_url': null,
      'body': 'Bastidores do papo de hoje à tarde. Vem com a gente!',
      'media_url': null,
      'media_type': null,
      'likes_count': 219,
      'user_liked': false,
      'created_at': '2026-07-14T08:00:00Z',
    },
  ],
  'meta': {'has_more': false, 'next_cursor': null},
}, 200);

void main() {
  // O botão de compartilhar (Issue 109) chama Clipboard.setData, que usa o
  // channel 'flutter/platform' — sem mock, o `await` fica pendurado pra
  // sempre em vez de lançar (nem completa, nem dá MissingPluginException),
  // travando o teste em silêncio até o timeout.
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') return null;
        return null;
      });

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

  testWidgets('Linha carrega o feed, mostra posts e alterna curtida', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/feed': _feedResponse,
      'POST /linha/p1/like': (_) => _json({
        'data': {'post_id': 'p1', 'liked': true, 'likes_count': 483},
      }, 200),
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LinhaTab(
            active: true,
            onTendenciaTap: () {},
            onComunidadeTap: () {},
          ),
        ),
      ),
    );

    // Skeleton primeiro, depois o feed carregado.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Linha do Tempo'), findsOneWidget);
    expect(find.text('Jerusa Drummond'), findsWidgets);

    final likeIcon = find.byIcon(Icons.favorite_border_rounded).first;
    expect(likeIcon, findsOneWidget);

    await tester.tap(likeIcon);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
  });

  testWidgets('Issue 109/comentários: comentar abre o bottom sheet e '
      'compartilhar copia o link', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /linha/feed': _feedResponse,
      'GET /linha/p1/comments': (_) => _json({
        'data': <dynamic>[],
        'meta': {'total': 0},
      }, 200),
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LinhaTab(
            active: true,
            onTendenciaTap: () {},
            onComunidadeTap: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));

    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Comentários'), findsOneWidget);
    expect(find.text('Seja o primeiro a comentar.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.share_outlined).first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Link copiado.'), findsOneWidget);
  });

  testWidgets(
    'tocar num post abre o viewer em tela cheia e navega entre posts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2200);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /linha/feed': _feedResponse,
        'GET /linha/p2/comments': (_) => _json({
          'data': <dynamic>[],
          'meta': {'total': 0},
        }, 200),
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: LinhaTab(
              active: true,
              onTendenciaTap: () {},
              onComunidadeTap: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      // O header do primeiro post ("Jerusa Drummond") abre o viewer.
      await tester.tap(find.text('Jerusa Drummond').first);
      await tester.pumpAndSettle();

      // Tela cheia: botão de fechar visível.
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      // Arrasta pra cima (PageView vertical) — vai pro próximo post.
      // Mais que a altura da viewport, pra garantir que passe do threshold
      // de troca de página independente da velocidade do gesto.
      await tester.drag(find.byType(PageView), const Offset(0, -2400));
      await tester.pumpAndSettle();

      expect(find.text('Voz Delas'), findsOneWidget);

      // Issue 109/comentários: comentar/compartilhar também operacionais em
      // tela cheia — o sheet fica sobreposto ao viewer (2 botões de fechar
      // coexistem na árvore: o do viewer e o do próprio sheet, por isso
      // `.last` pra fechar só o sheet).
      await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('Comentários'), findsOneWidget);
      expect(find.text('Seja o primeiro a comentar.'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.share_outlined).first);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Link copiado.'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // De volta ao feed contínuo.
      expect(find.text('Linha do Tempo'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    },
  );
}
