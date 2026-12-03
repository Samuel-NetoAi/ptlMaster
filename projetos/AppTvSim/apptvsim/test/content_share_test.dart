import 'dart:convert';
import 'dart:typed_data';
import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/services/shared_content_link.dart';
import 'package:apptvsim/app/services/pending_deep_link.dart';
import 'package:apptvsim/features/home/data/content_share_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:apptvsim/app/services/post_auth_navigation.dart';

class _Api implements HttpClientAdapter {
  _Api(this.url, {this.status = 200});
  final String url;
  final int status;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    expect(options.extra['skipAuth'], true);
    expect(options.extra['skipCanal'], true);
    return ResponseBody.fromString(
      jsonEncode({
        'data': {'url': url},
      }),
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
  testWidgets('link VOD pendente abre detalhe após login e é consumido', (
    tester,
  ) async {
    PendingDeepLink.clear();
    PendingDeepLink.contentId = 'program-id';
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, _) => TextButton(
            onPressed: () => navigateAfterAuth(context),
            child: const Text('Entrar'),
          ),
        ),
        GoRoute(path: '/main', builder: (_, _) => const Text('Home')),
        GoRoute(
          path: '/content/:id',
          builder: (_, state) => Text('Detalhe ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Detalhe program-id'), findsOneWidget);
    expect(PendingDeepLink.hasPending, false);
    await tester.pumpWidget(const SizedBox());
  });

  final host = ApiConfig.shortsPublicHost;
  test('links VOD e shorts preservam tipo, canal e destino', () {
    final vod = SharedContentLink.parse(
      Uri.parse('https://$host/c/tv-sim/content/abc-123'),
    )!;
    expect(vod.isShort, false);
    expect(vod.canalSlug, 'tv-sim');
    expect(vod.route, '/content/abc-123');
    expect(
      SharedContentLink.parse(Uri.parse('https://$host/shorts/abc'))!.route,
      '/shorts/abc',
    );
    expect(
      SharedContentLink.parse(
        Uri.parse('https://$host/c/tv/shorts/abc'),
      )!.isShort,
      true,
    );
  });
  test('links externos ou caminhos inválidos não navegam', () {
    for (final url in [
      'http://$host/c/tv/content/id',
      'https://evil.test/c/tv/content/id',
      'https://$host/c/tv/content/a%2Fb',
      'https://$host/c/tv/other/id',
      'https://$host:444/c/tv/content/id',
      'https://user@$host/c/tv/content/id',
    ]) {
      expect(SharedContentLink.parse(Uri.parse(url)), isNull, reason: url);
    }
  });
  test('limpeza da sessão descarta ambos os destinos pendentes', () {
    PendingDeepLink.contentId = 'vod';
    expect(PendingDeepLink.hasPending, true);
    PendingDeepLink.shortId = 'short';
    PendingDeepLink.clear();
    expect(PendingDeepLink.hasPending, false);
  });
  test('servidor confirma link compatível antes de compartilhar', () async {
    final dio = Dio()
      ..httpClientAdapter = _Api('https://$host/c/tv/content/id');
    expect(
      (await ContentShareRepository(
        dio: dio,
      ).getLink('id', canalSlug: 'tv')).path,
      '/c/tv/content/id',
    );
  });
  test(
    '404 do backend antigo e URLs incompatíveis não viram compartilhamento',
    () async {
      for (final url in [
        'https://evil.test/c/tv/content/id',
        'https://$host/c/other/content/id',
        'https://$host/c/tv/shorts/id',
        'https://$host/c/tv/content/other',
        'https://$host/c/tv/content/id?token=secret',
      ]) {
        final dio = Dio()..httpClientAdapter = _Api(url);
        await expectLater(
          ContentShareRepository(dio: dio).getLink('id', canalSlug: 'tv'),
          throwsFormatException,
        );
      }
      final dio = Dio()..httpClientAdapter = _Api('', status: 404);
      await expectLater(
        ContentShareRepository(dio: dio).getLink('id', canalSlug: 'tv'),
        throwsA(isA<DioException>()),
      );
    },
  );
}
