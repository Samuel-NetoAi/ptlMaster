import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/shorts/presentation/pages/explore_tab.dart';
import 'package:apptvsim/features/shorts/presentation/providers/short_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mesmo padrão de `community_repository_test.dart`: adapter roteado por
/// (método, caminho), sem precisar de rede real.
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'loads all 20 API examples across pages and refreshes on Tendência',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2280);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final cursors = <String?>[];
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /shorts/feed': (options) {
          final cursor = options.queryParameters['cursor'] as String?;
          cursors.add(cursor);
          final start = cursor == null ? 0 : int.parse(cursor);
          final end = (start + 8).clamp(0, 20);
          return _json({
            'data': [
              for (var i = start; i < end; i++)
                {
                  'id': 'api-example-$i',
                  'title': 'Vídeo de exemplo $i',
                  'video_url': '',
                  'duration_seconds': 30,
                  'likes_count': 0,
                  'views_count': 0,
                  'user_liked': false,
                },
            ],
            'meta': {
              'has_more': end < 20,
              'next_cursor': end < 20 ? '$end' : null,
            },
          }, 200);
        },
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: ExploreTab(
              active: true,
              onLinhaTap: () {},
              onComunidadeTap: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      PageView page() => tester.widget<PageView>(find.byType(PageView));
      expect(page().childrenDelegate.estimatedChildCount, 8);
      page().onPageChanged!(4);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(page().childrenDelegate.estimatedChildCount, 16);
      page().onPageChanged!(12);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(page().childrenDelegate.estimatedChildCount, 20);
      expect(cursors, [null, '8', '16']);
      await tester.tap(find.text('Tendência'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(cursors, [null, '8', '16', null]);
      expect(page().controller!.page, 0);
      expect(page().childrenDelegate.estimatedChildCount, 8);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Explorar: cabeçalho (Tendência, Comunidade, Linha) continua '
      'acessível quando o feed de shorts vem vazio '
      '(regressão do achado crítico da QA TV-110)', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2280);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /shorts/feed': (_) => _json({
        'data': <dynamic>[],
        'meta': {'has_more': false, 'next_cursor': null},
      }, 200),
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: ExploreTab(
            active: true,
            onLinhaTap: () {},
            onComunidadeTap: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // Feed genuinamente vazio — a mensagem de estado vazio deve aparecer.
    expect(find.text('Nenhum short disponível no momento.'), findsOneWidget);

    // Antes do fix (explore_tab.dart:553), o cabeçalho inteiro só existia
    // dentro do branch de feed populado — com feed vazio, as opções de
    // navegação ficavam inalcançáveis, sem qualquer
    // forma de sair da aba a não ser pela barra inferior.
    expect(find.text('Tendência'), findsOneWidget);
    expect(find.text('Comunidade'), findsOneWidget);
    expect(find.text('Linha do Tempo'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('explore-context-search')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.tune_rounded), findsNothing);
  });

  testWidgets(
    'Explorar: cabeçalho também continua acessível quando o feed falha ao '
    'carregar',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2280);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /shorts/feed': (_) => _json({
          'error': {'code': 'SERVER_ERROR', 'message': 'Falha simulada.'},
        }, 500),
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: ExploreTab(
              active: true,
              onLinhaTap: () {},
              onComunidadeTap: () {},
            ),
          ),
        ),
      );
      // _loadInitialFeed tenta 2 retries com 1500ms de delay entre eles
      // antes de desistir e mostrar o erro — pump além disso.
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 1600));

      expect(find.text('Tentar novamente'), findsOneWidget);
      expect(find.text('Tendência'), findsOneWidget);
      expect(find.text('Comunidade'), findsOneWidget);
      expect(find.text('Linha do Tempo'), findsOneWidget);
    },
  );

  testWidgets('Explorar: opção "Comunidade" aciona onComunidadeTap', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2280);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /shorts/feed': (_) => _json({
        'data': <dynamic>[],
        'meta': {'has_more': false, 'next_cursor': null},
      }, 200),
    });

    // Comunidade (assim como Linha) é uma aba oculta do MainShellPage, não
    // mais uma rota empurrada — o Explorar só precisa acionar o callback,
    // quem decide a troca de aba é o MainShellPage (testado à parte).
    var comunidadeTapped = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: ExploreTab(
            active: true,
            onLinhaTap: () {},
            onComunidadeTap: () => comunidadeTapped = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Comunidade'));
    await tester.pump();

    expect(comunidadeTapped, isTrue);
  });

  testWidgets('Explorar: opção "Linha" aciona onLinhaTap', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2280);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /shorts/feed': (_) => _json({
        'data': <dynamic>[],
        'meta': {'has_more': false, 'next_cursor': null},
      }, 200),
    });

    var linhaTapped = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: ExploreTab(
            active: true,
            onLinhaTap: () => linhaTapped = true,
            onComunidadeTap: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('Linha do Tempo'));
    await tester.pump();

    expect(linhaTapped, isTrue);
  });

  testWidgets(
    'Explorar: busca contextual prioriza o programa ligado ao short atual',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2280);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /shorts/feed': (_) => _json({
          'data': [
            {
              'id': 'short-1',
              'title': 'Cena em destaque',
              'creator': '@Perfil do canal',
              'hashtags': ['#drama'],
              'video_url': '',
              'duration_seconds': 30,
              'likes_count': 0,
              'views_count': 0,
              'comments_count': 0,
              'user_liked': false,
              'related_content': {
                'id': 'programa-1',
                'title': 'Programa Atual',
                'type': 'series',
                'thumbnail_url': null,
              },
            },
          ],
          'meta': {'has_more': false, 'next_cursor': null},
        }, 200),
      });

      String? contextualQuery;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: ExploreTab(
              active: true,
              onLinhaTap: () {},
              onComunidadeTap: () {},
              onSearchTap: (query) => contextualQuery = query,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.byKey(const ValueKey('explore-context-search')));
      await tester.pump();

      expect(contextualQuery, 'Programa Atual');
    },
  );

  testWidgets('Explorar: favoritar um short atualiza o mesmo provider que '
      'ShortDetailPage consome — regressão da auditoria de 2026-08-14 '
      '(favoritar na tela de detalhe não refletia em Explorar, cada tela '
      'guardava sua própria cópia local do estado)', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2280);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
      'GET /shorts/feed': (_) => _json({
        'data': [
          {
            'id': 'short-1',
            'title': 'Cena em destaque',
            'creator': '@Perfil do canal',
            'hashtags': ['#drama'],
            'video_url': '',
            'duration_seconds': 30,
            'likes_count': 0,
            'views_count': 0,
            'comments_count': 0,
            'user_liked': false,
            'related_content': null,
          },
        ],
        'meta': {'has_more': false, 'next_cursor': null},
      }, 200),
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: ExploreTab(
            active: true,
            onLinhaTap: () {},
            onComunidadeTap: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));

    bool isShort1Favorited() =>
        container
            .read(shortFavoritesControllerProvider)
            .value
            ?.contains('short-1') ??
        false;

    expect(isShort1Favorited(), isFalse);
    // O rótulo ("Favoritar"/"Favoritado") só existe como Semantics label
    // pra leitor de tela — o botão em si é só o ícone.
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);

    // Toca o botão de favoritar dentro do ExploreTab — o mesmo provider
    // (shortFavoritesControllerProvider) é o que ShortDetailPage/
    // _ShortDetailVideo lê e escreve; antes da unificação, cada tela
    // tinha seu próprio Set local e essa mudança não seria visível fora
    // do ExploreTab.
    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      isShort1Favorited(),
      isTrue,
      reason:
          'o toggle feito dentro do ExploreTab precisa aparecer no '
          'container compartilhado — é o que garante que ShortDetailPage, '
          'lendo o mesmo container/provider, veria o favorito também',
    );
    expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
  });

  group('botão de segurança', () {
    // O Explorar tem animação contínua: pumpAndSettle nunca termina.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<List<String>> pumpFeed(
      WidgetTester tester, {
      int reportStatus = 200,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2280);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final calls = <String>[];
      ApiClient.instance.dio.httpClientAdapter = _ScriptedAdapter({
        'GET /shorts/feed': (_) => _json({
          'data': [
            for (var i = 0; i < 3; i++)
              {
                'id': 'short-$i',
                'title': 'Vídeo $i',
                'hashtags': ['#politica', 'brasil'],
                'related_content': {
                  'id': 'te-conto-uai',
                  'title': 'Te Conto Uai',
                  'type': 'series',
                },
                'video_url': '',
                'duration_seconds': 30,
                'likes_count': 0,
                'views_count': 0,
                'user_liked': false,
              },
          ],
          'meta': {'has_more': false, 'next_cursor': null},
        }, 200),
        'PUT /shorts/short-0/interest': (options) {
          final body = options.data as Map;
          calls.add(
            'interest:${body['value']}:${body['reason']}:${body['note']}',
          );
          return _json({'data': {}}, 200);
        },
        'DELETE /shorts/short-0/interest': (_) {
          calls.add('undo:interest');
          return _json({'data': {}}, 200);
        },
        'DELETE /shorts/short-0/report': (_) {
          calls.add('undo:report');
          return _json({'data': {}}, 200);
        },
        'POST /shorts/short-0/report': (options) {
          calls.add('report:${(options.data as Map)['reason']}');
          return _json({'data': {}}, reportStatus);
        },
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            // No app o Explorar vive dentro do Scaffold do shell — é ele
            // que mostra os avisos (SnackBar).
            home: Scaffold(
              body: ExploreTab(
                active: true,
                onLinhaTap: () {},
                onComunidadeTap: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('short-safety-button')).first);
      await settle(tester);
      expect(find.text('Tenho interesse'), findsOneWidget);
      expect(find.text('Não tenho interesse'), findsOneWidget);
      expect(find.text('Denunciar anúncio'), findsOneWidget);
      return calls;
    }

    testWidgets('Denunciar anúncio aparece em vermelho', (tester) async {
      await pumpFeed(tester);
      final label = tester.widget<Text>(find.text('Denunciar anúncio'));
      expect(label.style?.color, const Color(0xFFFF4D5E));
    });

    testWidgets('não tenho interesse oculta e avança para o próximo', (
      tester,
    ) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Não tenho interesse'));
      await settle(tester);
      // Programa ou conteúdo — "só este vídeo" não existe mais.
      expect(find.text('O que você não quer ver?'), findsOneWidget);
      expect(find.text('Não quero este programa'), findsOneWidget);
      expect(find.text('Ver menos de Te Conto Uai'), findsOneWidget);
      expect(find.text('Só este vídeo'), findsNothing);
      await tester.tap(find.text('Não quero este conteúdo'));
      await settle(tester);
      // Texto opcional sobre o que não curtiu.
      await tester.enterText(
        find.byKey(const ValueKey('short-not-interested-note-field')),
        'Não quero vídeos sobre vape',
      );
      await tester.tap(
        find.byKey(const ValueKey('short-not-interested-note-send')),
      );
      await settle(tester);

      expect(calls, [
        'interest:not_interested:topic:Não quero vídeos sobre vape',
      ]);
      expect(
        find.text('Vamos mostrar menos conteúdos como este.'),
        findsOneWidget,
      );
      final page = tester.widget<PageView>(find.byType(PageView));
      expect(page.controller!.page, 1);
    });

    testWidgets('ver menos do programa manda o motivo e avisa', (tester) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Não tenho interesse'));
      await settle(tester);
      await tester.tap(find.text('Não quero este programa'));
      await settle(tester);

      expect(calls, ['interest:not_interested:program:null']);
      expect(find.text('Vamos mostrar menos de Te Conto Uai.'), findsOneWidget);
      // Aviso no meio da tela, não embaixo.
      final center = tester.getCenter(
        find.byKey(const ValueKey('center-toast')),
      );
      expect(center.dy, closeTo(2280 / 2, 40));
    });

    testWidgets('desfazer devolve o vídeo e retira a opinião', (tester) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Não tenho interesse'));
      await settle(tester);
      await tester.tap(find.text('Não quero este programa'));
      await settle(tester);
      PageController controller() =>
          tester.widget<PageView>(find.byType(PageView)).controller!;
      expect(controller().page, 1);

      await tester.tap(find.byKey(const ValueKey('center-toast-action')));
      await settle(tester);

      expect(calls, ['interest:not_interested:program:null', 'undo:interest']);
      expect(controller().page, 0);
      expect(find.byKey(const ValueKey('explore-hidden-short')), findsNothing);
    });

    testWidgets('desfazer a denúncia retira a denúncia', (tester) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Denunciar anúncio'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('short-report-reason-spam')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('center-toast-action')));
      await settle(tester);

      expect(calls, ['report:spam', 'undo:report']);
    });

    testWidgets('pular o texto envia só o motivo', (tester) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Não tenho interesse'));
      await settle(tester);
      await tester.tap(find.text('Não quero este conteúdo'));
      await settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('short-not-interested-note-skip')),
      );
      await settle(tester);

      expect(calls, ['interest:not_interested:topic:null']);
    });

    testWidgets('denúncia pede o motivo e envia', (tester) async {
      final calls = await pumpFeed(tester);
      await tester.tap(find.text('Denunciar anúncio'));
      await settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('short-report-reason-misleading')),
      );
      await settle(tester);

      expect(calls, ['report:misleading']);
      expect(
        find.text(
          'Denúncia enviada. Obrigado por ajudar a manter a TV SIM segura.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('falha no envio não finge que a denúncia chegou', (
      tester,
    ) async {
      await pumpFeed(tester, reportStatus: 404);
      await tester.tap(find.text('Denunciar anúncio'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('short-report-reason-spam')));
      await settle(tester);

      expect(
        find.text(
          'Não foi possível enviar a denúncia agora. O vídeo foi ocultado para você.',
        ),
        findsOneWidget,
      );
    });
  });
}
