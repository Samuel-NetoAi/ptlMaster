import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/content_detail_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/player/data/playback_progress_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Watchlist extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => [];
}

class _Adapter implements HttpClientAdapter {
  int status = 200;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'data': {'position_seconds': 0, 'completed': false},
    }),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
  @override
  void close({bool force = false}) {}
}

const _detail = ContentDetail(
  id: 'program',
  title: 'Programa de teste',
  type: 'series',
  heroImageUrl: '',
  thumbnailUrl: '',
  synopsis: '',
  releaseYear: 2026,
  isPremium: false,
  genres: [],
  seasons: [
    ContentSeason(
      id: 'season',
      title: 'Temporada 1',
      releaseYear: 2026,
      episodes: [
        ContentEpisode(
          id: 'ep1',
          number: 1,
          title: 'Primeiro episódio',
          synopsis: '',
          durationMinutes: 60,
          thumbnailUrl: '',
        ),
        ContentEpisode(
          id: 'ep2',
          number: 2,
          title: 'Segundo episódio',
          synopsis: '',
          durationMinutes: 60,
          thumbnailUrl: '',
        ),
      ],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Adapter adapter;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthStorage.instance.saveTokens(
      accessToken: 'test',
      refreshToken: 'test',
      expiresIn: 3600,
      accountId: 'A',
      accountEmail: 'a@example.com',
      isAdmin: false,
    );
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    AppRouter.authNotifier.setAuthenticated(true);
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    adapter = _Adapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });
  Future<void> mount(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(432, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/content/program',
      routes: [
        GoRoute(
          path: '/content/:id',
          builder: (_, _) => const ContentDetailPage(contentId: 'program'),
        ),
        GoRoute(
          path: '/player/:id',
          builder: (_, state) => Scaffold(
            body: Text('Player: ${state.uri.queryParameters['episodeId']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          contentDetailProvider.overrideWith((ref, id) async => _detail),
          watchlistControllerProvider.overrideWith(() => _Watchlist()),
          catalogTrendingProvider.overrideWith((ref) async => []),
          catalogNewReleasesProvider.overrideWith((ref) async => []),
          catalogSeriesProvider.overrideWith((ref) async => []),
        ],
        child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> saveSecond() async {
    await PlaybackProgressStorage.instance.save(
      contentId: 'program',
      episodeId: 'ep2',
      positionSeconds: 1565,
      completed: false,
    );
  }

  testWidgets('Hero do detalhe retoma episódio salvo em vez do primeiro', (
    tester,
  ) async {
    await saveSecond();
    await mount(tester);
    await tester.tap(
      find.byKey(const ValueKey('content-detail-primary-action')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Player: ep2'), findsOneWidget);
  });
  testWidgets(
    'escolha explícita de episódio prevalece sobre último assistido',
    (tester) async {
      await saveSecond();
      await mount(tester);
      final episode = find.text('Primeiro episódio');
      await tester.scrollUntilVisible(
        episode,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(episode);
      await tester.pumpAndSettle();
      expect(find.text('Player: ep1'), findsOneWidget);
    },
  );
  testWidgets('sem histórico começa no primeiro episódio', (tester) async {
    await mount(tester);
    await tester.tap(
      find.byKey(const ValueKey('content-detail-primary-action')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Player: ep1'), findsOneWidget);
  });
  testWidgets(
    'falha ao consultar histórico não abre episódio errado e permite repetir',
    (tester) async {
      adapter.status = 503;
      await mount(tester);
      await tester.tap(
        find.byKey(const ValueKey('content-detail-primary-action')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível abrir o conteúdo. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.text('Player: ep1'), findsNothing);
      adapter.status = 200;
      await tester.tap(
        find.byKey(const ValueKey('content-detail-primary-action')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Player: ep1'), findsOneWidget);
    },
  );
}
