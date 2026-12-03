import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/features/auth/data/google_browser_auth.dart';
import 'package:apptvsim/features/auth/presentation/pages/google_browser_login_page.dart';
import 'package:dio/dio.dart';
import 'package:go_router/go_router.dart';
import 'package:apptvsim/app/services/deep_link_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements GoogleLoginStore {
  PendingGoogleLogin? value;
  @override
  Future<PendingGoogleLogin?> read() async => value;
  @override
  Future<void> write(PendingGoogleLogin pending) async => value = pending;
  @override
  Future<void> clear() async => value = null;
}

class Adapter implements HttpClientAdapter {
  Adapter(this.respond);
  final ResponseBody Function(RequestOptions request) respond;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody reply(Map<String, dynamic> value, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(value),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Future<void> flushFrames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryStore store;
  late Dio dio;
  late Adapter adapter;
  late GoogleBrowserAuth flow;
  late List<Uri> opened;
  Map<String, dynamic> startData({String? url}) => {
    'data': {
      'transaction_id': 'transaction',
      'browser_url':
          url ??
          'https://api-streaming.tvsimbrasil.com.br/auth/google/browser/start?ticket=opaque',
      'expires_at': DateTime.now()
          .add(const Duration(minutes: 5))
          .toUtc()
          .toIso8601String(),
    },
  };
  setUp(() {
    store = MemoryStore();
    dio = Dio(
      BaseOptions(baseUrl: 'https://api-streaming.tvsimbrasil.com.br/api'),
    );
    adapter = Adapter(
      (r) => r.path.endsWith('/start')
          ? reply(startData(), 201)
          : reply({
              'data': {'status': 'pending'},
            }, 202),
    );
    dio.httpClientAdapter = adapter;
    opened = [];
    flow = GoogleBrowserAuth(
      dio: dio,
      store: store,
      deviceId: () async => 'device',
      openBrowser: (uri) async {
        expect(
          store.value,
          isNotNull,
          reason: 'Persist the verifier before leaving the app',
        );
        opened.add(uri);
        return true;
      },
    );
  });

  test(
    'mail delivery errors preserve the pending login and show server guidance',
    () async {
      final pending = await flow.start();
      for (final code in [
        'GOOGLE_LINK_MAIL_UNAVAILABLE',
        'GOOGLE_LINK_MAIL_FAILED',
      ]) {
        adapter = Adapter(
          (_) => reply({
            'error': {
              'code': code,
              'message':
                  'O envio de confirmação está indisponível. Tente novamente mais tarde.',
            },
          }, 503),
        );
        dio.httpClientAdapter = adapter;
        await expectLater(
          flow.sendLinkCode(pending),
          throwsA(
            isA<GoogleBrowserFailure>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', contains('indisponível'))
                .having((e) => e.retryable, 'retryable', isTrue),
          ),
        );
        expect(store.value, same(pending));
      }
    },
  );

  test('S256 matches RFC 7636 vector', () {
    expect(
      GoogleBrowserAuth.challengeFor(
        'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk',
      ),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });
  test(
    'start persists secret, sends only challenge and opens trusted external URL',
    () async {
      final pending = await flow.start();
      final request = adapter.requests.single.data as Map;
      expect(request.containsKey('code_verifier'), false);
      expect(
        request['code_challenge'],
        GoogleBrowserAuth.challengeFor(pending.verifier),
      );
      expect(opened.single.queryParameters.containsKey('code_verifier'), false);
      final restored = await flow.restore();
      expect(restored!.verifier, pending.verifier);
    },
  );
  test('untrusted browser URL is never opened', () async {
    dio.httpClientAdapter = Adapter(
      (_) => reply(
        startData(url: 'https://evil.example/auth/google/browser/start'),
      ),
    );
    await expectLater(flow.start(), throwsA(isA<GoogleBrowserFailure>()));
    expect(opened, isEmpty);
    expect(store.value, isNull);
  });
  test(
    'completion sends proof and preserves pending state during linking',
    () async {
      final pending = await flow.start();
      expect(await flow.complete(pending), isNull);
      dio.httpClientAdapter = Adapter(
        (r) => reply({
          'error': {
            'code': 'GOOGLE_LINK_REQUIRED',
            'message': 'Confirme sua conta.',
          },
        }, 409),
      );
      await expectLater(
        flow.complete(pending),
        throwsA(
          isA<GoogleBrowserFailure>().having(
            (e) => e.code,
            'code',
            'GOOGLE_LINK_REQUIRED',
          ),
        ),
      );
      expect(store.value, isNotNull);
    },
  );
  test(
    'simultaneous completion and a recreated screen consume the attempt only once',
    () async {
      final pending = await flow.start();
      adapter = Adapter(
        (_) => reply({
          'data': {
            'access_token': 'access',
            'refresh_token': 'refresh',
            'user': {'email': 'user@example.com'},
          },
        }),
      );
      dio.httpClientAdapter = adapter;
      final results = await Future.wait([
        flow.complete(pending),
        flow.complete(PendingGoogleLogin.fromJson(pending.toJson())),
      ]);
      expect(adapter.requests, hasLength(1));
      expect(results.first!['access_token'], 'access');
      expect(results.last, same(results.first));
      // A new page can poll after the response but before secure storage
      // finishes saving it. It must receive that same issued session.
      expect(await flow.complete(pending), same(results.first));
      expect(adapter.requests, hasLength(1));
      flow.acknowledgeCompletion(pending);
      dio.httpClientAdapter = Adapter(
        (_) => reply({
          'error': {
            'code': 'GOOGLE_FLOW_FINISHED',
            'message': 'A tentativa terminou.',
          },
        }, 409),
      );
      await expectLater(
        flow.complete(pending),
        throwsA(isA<GoogleBrowserFailure>()),
      );
    },
  );

  test(
    'pending and transient failures remain pollable with the same proof',
    () async {
      final pending = await flow.start();
      var calls = 0;
      dio.httpClientAdapter = Adapter((_) {
        calls++;
        return calls == 2
            ? reply({
                'error': {'code': 'UNAVAILABLE', 'message': 'Tente novamente.'},
              }, 503)
            : reply({
                'data': {'status': 'pending'},
              }, 202);
      });
      expect(await flow.complete(pending), isNull);
      await expectLater(
        flow.complete(pending),
        throwsA(isA<GoogleBrowserFailure>()),
      );
      expect(await flow.complete(pending), isNull);
      expect(calls, 3);
    },
  );

  test('a different verifier never reuses a successful session', () async {
    final pending = await flow.start();
    dio.httpClientAdapter = Adapter(
      (_) => reply({
        'data': {'access_token': 'access'},
      }),
    );
    await flow.complete(pending);
    dio.httpClientAdapter = Adapter(
      (_) => reply({
        'error': {
          'code': 'GOOGLE_FLOW_INVALID',
          'message': 'Tentativa inválida.',
        },
      }, 400),
    );
    await expectLater(
      flow.complete(
        PendingGoogleLogin(
          id: pending.id,
          verifier: 'other-proof',
          expiresAt: pending.expiresAt,
        ),
      ),
      throwsA(isA<GoogleBrowserFailure>()),
    );
  });

  test('cancelling clears local proof even when offline', () async {
    final pending = await flow.start();
    dio.httpClientAdapter = Adapter(
      (r) => throw DioException(
        requestOptions: r,
        type: DioExceptionType.connectionError,
      ),
    );
    await flow.cancel(pending);
    expect(store.value, isNull);
  });
  test('expired pending attempt cannot be restored', () async {
    store.value = PendingGoogleLogin(
      id: 'old',
      verifier: 'secret',
      expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    await expectLater(
      flow.restore(),
      throwsA(
        isA<GoogleBrowserFailure>().having(
          (e) => e.code,
          'code',
          'GOOGLE_FLOW_EXPIRED',
        ),
      ),
    );
    expect(store.value, isNull);
  });
  test('return links carry no credentials and reject unexpected hosts', () {
    expect(
      GoogleBrowserAuth.isReturnLink(
        Uri.parse(
          'https://api-streaming.tvsimbrasil.com.br/auth/google/complete',
        ),
      ),
      true,
    );
    expect(
      GoogleBrowserAuth.isReturnLink(
        Uri.parse('https://evil.example/auth/google/complete'),
      ),
      false,
    );
    expect(
      GoogleBrowserAuth.isReturnLink(
        Uri.parse(
          'https://api-streaming.tvsimbrasil.com.br/auth/google/complete?token=secret',
        ),
      ),
      false,
    );
  });
  testWidgets(
    'polling pauses in background and resumes without reopening browser',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: GoogleBrowserLoginPage(flow: flow)),
        ),
      );
      await flushFrames(tester);
      expect(opened.length, 1);
      await tester.pump(const Duration(seconds: 3));
      await flushFrames(tester);
      final completed = adapter.requests
          .where((r) => r.path.endsWith('/complete'))
          .length;
      expect(completed, greaterThan(0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 9));
      expect(
        adapter.requests.where((r) => r.path.endsWith('/complete')).length,
        completed,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await flushFrames(tester);
      expect(
        adapter.requests.where((r) => r.path.endsWith('/complete')).length,
        greaterThan(completed),
      );
      expect(opened.length, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'claiming completion while Google is pending keeps the login screen',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: GoogleBrowserLoginPage(flow: flow)),
        ),
      );
      await flushFrames(tester);
      await tester.tap(find.text('Já concluí no navegador'));
      await flushFrames(tester);
      expect(
        adapter.requests.where((r) => r.path.endsWith('/complete')),
        hasLength(1),
      );
      expect(find.byType(GoogleBrowserLoginPage), findsOneWidget);
      expect(
        find.text('Conclua o login no navegador e volte ao TV Sim.'),
        findsOneWidget,
      );
      expect(store.value, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Google return preserves a pushed login page and its active attempt',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Login')),
          ),
          GoRoute(
            path: GoogleBrowserLoginPage.routeName,
            builder: (_, _) => GoogleBrowserLoginPage(flow: flow),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await flushFrames(tester);
      // Match the real LoginPage: this is an imperative push, not a go.
      router.push<void>(GoogleBrowserLoginPage.routeName);
      await flushFrames(tester);
      final originalPage = tester.state(find.byType(GoogleBrowserLoginPage));
      expect(opened, hasLength(1));
      DeepLinkService.resumeGoogleLogin(router);
      DeepLinkService.resumeGoogleLogin(router);
      await flushFrames(tester);
      expect(
        tester.state(find.byType(GoogleBrowserLoginPage)),
        same(originalPage),
      );
      expect(opened, hasLength(1));
      expect(
        adapter.requests.where((r) => r.path.endsWith('/cancel')),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'cold start restores pending proof instead of opening a new login',
    (tester) async {
      store.value = PendingGoogleLogin(
        id: 'pending',
        verifier: 'old-proof',
        expiresAt: DateTime.now().add(const Duration(minutes: 2)),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: GoogleBrowserLoginPage(flow: flow)),
        ),
      );
      await flushFrames(tester);
      expect(opened, isEmpty);
      await tester.pump(const Duration(seconds: 3));
      await flushFrames(tester);
      expect((adapter.requests.last.data as Map)['code_verifier'], 'old-proof');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
