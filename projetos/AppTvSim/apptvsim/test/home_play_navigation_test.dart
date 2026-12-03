import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/presentation/pages/home_tab.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/presentation/sources/home_data_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Source implements HomeDataSource {
  @override
  String get id => 'test';
  @override
  bool get supportsContentNavigation => true;
  @override
  bool get useThemeSurfaces => false;
  @override
  Future<void> refresh(WidgetRef ref) async {}
  @override
  HomeSections watch(WidgetRef ref) => const HomeSections(
    categories: AsyncData([]),
    hero: AsyncData([
      HomeHeroEntry(
        item: ChannelHeroItem(
          id: 'program',
          title: 'Programa',
          subtitle: 'Série',
          primaryActionLabel: 'Assistir',
        ),
        imageSource: 'sample-cover:jerusa',
      ),
    ]),
    exclusivesTitle: 'Novidades',
    exclusives: AsyncData([]),
    topTenTitle: 'TOP 10',
    topTen: AsyncData([]),
    continueWatching: AsyncData([]),
    watchlist: AsyncData([]),
    shelves: [],
  );
}

const _detail = ContentDetail(
  id: 'program',
  title: 'Programa',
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
      title: 'Temporada',
      releaseYear: 2026,
      episodes: [
        ContentEpisode(
          id: 'ep-1',
          number: 1,
          title: 'Primeiro',
          synopsis: '',
          durationMinutes: 30,
          thumbnailUrl: '',
        ),
        ContentEpisode(
          id: 'ep-2',
          number: 2,
          title: 'Segundo',
          synopsis: '',
          durationMinutes: 30,
          thumbnailUrl: '',
        ),
      ],
    ),
  ],
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'auth_account_id': 'test-account',
    });
    FlutterSecureStorage.setMockInitialValues({});
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
  });
  for (final resume in [false, true]) {
    testWidgets(
      'Assistir abre player ${resume ? 'no episódio salvo' : 'no primeiro episódio'} e informações abre detalhes',
      (tester) async {
        tester.view.physicalSize = const Size(393, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        ApiClient.init();
        ApiClient.instance.dio.interceptors.clear();
        ApiClient.instance.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'data': {
                      'episode_id': resume ? 'ep-2' : null,
                      'position_seconds': resume ? 120 : 0,
                      'completed': false,
                    },
                  },
                ),
              );
            },
          ),
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: HomeTab(
                  dataSource: _Source(),
                  onLibraryTap: () {},
                  onDtvTap: () {},
                ),
              ),
            ),
            GoRoute(
              path: '/player/:id',
              builder: (_, state) => Scaffold(
                body: Text('player:${state.uri.queryParameters['episodeId']}'),
              ),
            ),
            GoRoute(
              path: '/content/:id',
              builder: (_, _) => const Scaffold(body: Text('detalhes')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              contentDetailProvider(
                'program',
              ).overrideWith((ref) async => _detail),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(
          find.byKey(const ValueKey('channel-hero-primary-action')),
        );
        await tester.pumpAndSettle();
        expect(find.text('player:${resume ? 'ep-2' : 'ep-1'}'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('channel-hero-secondary-action')),
        );
        await tester.pumpAndSettle();
        expect(find.text('detalhes'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
