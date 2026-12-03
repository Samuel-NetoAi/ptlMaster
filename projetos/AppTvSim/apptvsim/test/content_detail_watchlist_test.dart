import 'package:apptvsim/app/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:apptvsim/features/home/presentation/widgets/movie_details_panel.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/content_detail_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Duplica o estado em memória, sem tocar em [WatchlistRepository]
/// (que hidrata via rede) — isola o teste do backend, igual a um dublê.
class _FakeWatchlistController extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => const <WatchlistEntry>[];

  @override
  Future<void> toggle(String contentId) async {
    final current = state.value ?? const <WatchlistEntry>[];
    final alreadySaved = current.any((entry) => entry.contentId == contentId);
    state = AsyncValue.data(
      alreadySaved
          ? current.where((entry) => entry.contentId != contentId).toList()
          : [
              ...current,
              WatchlistEntry(
                id: contentId,
                contentId: contentId,
                addedAt: null,
                content: const ContentCard(
                  id: 's1',
                  title: 'Jerusa Defende',
                  type: 'series',
                  thumbnailUrl: '',
                  releaseYear: 2025,
                  isPremium: false,
                ),
              ),
            ],
    );
  }
}

const _detail = ContentDetail(
  id: 's1',
  title: 'Jerusa Defende',
  type: 'movie',
  heroImageUrl: '',
  thumbnailUrl: '',
  synopsis: 'Sinopse de teste.',
  releaseYear: 2025,
  isPremium: false,
  genres: ['Drama'],
);

void main() {
  setUpAll(ApiClient.init);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
  });

  testWidgets(
    "botão de watchlist na página de detalhe adiciona e remove da lista",
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          catalogTrendingProvider.overrideWith((ref) async => const []),
          catalogNewReleasesProvider.overrideWith((ref) async => const []),
          contentDetailProvider.overrideWith((ref, contentId) async => _detail),
          watchlistControllerProvider.overrideWith(
            () => _FakeWatchlistController(),
          ),
          catalogMoviesProvider.overrideWith(
            (ref) async => const <ContentCard>[],
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ContentDetailPage(contentId: 's1'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      bool isS1Saved() =>
          container
              .read(watchlistControllerProvider)
              .value
              ?.any((entry) => entry.contentId == 's1') ??
          false;

      expect(isS1Saved(), isFalse);
      await tester.scrollUntilVisible(
        find.text('Minha lista'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Minha lista'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(isS1Saved(), isTrue);
      expect(find.text('Na lista'), findsOneWidget);

      await tester.tap(find.text('Na lista'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(isS1Saved(), isFalse);
      expect(find.text('Minha lista'), findsOneWidget);
    },
  );
  testWidgets(
    'synopsis expands on text tap without a button and details preserve episodes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final detail = ContentDetail(
        id: 'series',
        title: 'Programa',
        director: 'Diretora de teste',
        cast: const ['Atriz de teste'],
        participants: const ['Participante de teste'],
        producers: const ['Produtor de teste'],
        productionCompany: 'Empresa de teste',
        rating: '14',
        ratingDescriptors: const ['Violência', 'Linguagem imprópria'],
        ratingReason: 'Contém cenas de violência e linguagem imprópria.',
        type: 'series',
        heroImageUrl: '',
        thumbnailUrl: '',
        synopsis: List.filled(20, 'Sinopse do programa.').join(' '),
        releaseYear: 2026,
        isPremium: false,
        genres: const [],
        seasons: const [
          ContentSeason(
            id: 'season',
            title: 'Temporada 1',
            releaseYear: 2026,
            episodes: [
              ContentEpisode(
                id: 'episode',
                number: 1,
                title: 'Único episódio',
                synopsis:
                    'Sinopse do episódio com uma descrição detalhada de seus acontecimentos. '
                    'O texto completo continua no cadastro, mas a prévia deve ocupar apenas duas linhas.',
                durationMinutes: 30,
                thumbnailUrl: '',
              ),
            ],
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogTrendingProvider.overrideWith((ref) async => const []),
            catalogNewReleasesProvider.overrideWith((ref) async => const []),
            contentDetailProvider.overrideWith((ref, id) async => detail),
            catalogSeriesProvider.overrideWith((ref) async => const []),
            watchlistControllerProvider.overrideWith(
              () => _FakeWatchlistController(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ContentDetailPage(contentId: 'series'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scrollable.position.jumpTo(40);
      await tester.pump();
      expect(
        tester
            .getSize(find.byKey(const ValueKey('content-detail-hero')))
            .height,
        greaterThan(300),
      );
      final synopsis = tester.widget<Text>(
        find.byKey(const ValueKey('content-detail-synopsis')),
      );
      expect(synopsis.data, detail.synopsis);
      expect(synopsis.maxLines, 3);
      final synopsisFinder = find.byKey(
        const ValueKey('content-detail-synopsis'),
      );
      await Scrollable.ensureVisible(
        tester.element(synopsisFinder),
        alignment: .25,
      );
      await tester.pumpAndSettle();
      final collapsedHeight = tester.getSize(synopsisFinder).height;
      await tester.tapAt(
        tester.getTopLeft(synopsisFinder) + const Offset(20, 10),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(synopsisFinder).maxLines, isNull);
      expect(tester.widget<Text>(synopsisFinder).data, detail.synopsis);
      expect(
        tester.getSize(synopsisFinder).height,
        greaterThan(collapsedHeight),
      );
      await tester.tapAt(
        tester.getTopLeft(synopsisFinder) + const Offset(20, 10),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(synopsisFinder).maxLines, 3);
      expect(tester.getSize(synopsisFinder).height, collapsedHeight);
      expect(find.text('Ver mais'), findsNothing);
      expect(find.text('Ver menos'), findsNothing);
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final episodesTop = tester
          .getTopLeft(
            find.byKey(const ValueKey('content-detail-episodes-section')),
          )
          .dy;
      expect(episodesTop, lessThanOrEqualTo(kToolbarHeight + 1));
      expect(find.text('1. Único episódio').hitTestable(), findsOneWidget);
      final episodeSynopsisFinder = find.byKey(
        const ValueKey('episode-synopsis-episode'),
      );
      final episodeSynopsis = tester.widget<Text>(episodeSynopsisFinder);
      expect(
        episodeSynopsis.data,
        detail.seasons.first.episodes.first.synopsis,
      );
      expect(episodeSynopsis.maxLines, 2);
      expect(episodeSynopsis.overflow, TextOverflow.ellipsis);
      expect(tester.getSize(episodeSynopsisFinder).height, lessThan(40));

      await tester.tap(find.text('DETALHES'));
      await tester.pumpAndSettle();
      expect(find.text('Diretora de teste'), findsOneWidget);
      expect(find.text('Atriz de teste'), findsOneWidget);
      expect(find.text('Participante de teste'), findsOneWidget);
      expect(find.text('Produtor de teste'), findsOneWidget);
      expect(find.text('Empresa de teste'), findsOneWidget);
      expect(find.text('Violência'), findsOneWidget);
      expect(
        find.text('Contém cenas de violência e linguagem imprópria.'),
        findsOneWidget,
      );
      expect(find.text('1. Único episódio'), findsNothing);
      await tester.ensureVisible(find.text('EPISÓDIOS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('EPISÓDIOS'));
      await tester.pumpAndSettle();
      expect(find.text('1. Único episódio'), findsOneWidget);

      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'movie tabs separate film details from horizontal related carousels',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogTrendingProvider.overrideWith((ref) async => const []),
            catalogNewReleasesProvider.overrideWith(
              (ref) async => const [
                ContentCard(
                  id: 'new-movie',
                  title: 'Novo filme',
                  type: 'movie',
                  thumbnailUrl: '',
                  releaseYear: 2026,
                  isPremium: false,
                ),
              ],
            ),
            contentDetailProvider.overrideWith((ref, id) async => _detail),
            watchlistControllerProvider.overrideWith(
              () => _FakeWatchlistController(),
            ),
            catalogMoviesProvider.overrideWith(
              (ref) async => const [
                ContentCard(
                  id: 'similar',
                  title: 'Mesmo gênero',
                  type: 'movie',
                  thumbnailUrl: '',
                  releaseYear: 2026,
                  isPremium: false,
                  genres: ['Drama'],
                ),
                ContentCard(
                  id: 'other',
                  title: 'Outra opção',
                  type: 'movie',
                  thumbnailUrl: '',
                  releaseYear: 2026,
                  isPremium: false,
                ),
              ],
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const ContentDetailPage(contentId: 's1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(find.text('EPISÓDIOS'), findsNothing);
      expect(find.text('Detalhes').hitTestable(), findsOneWidget);
      expect(find.text('Relacionado').hitTestable(), findsOneWidget);
      expect(find.byType(MovieDetailsPanel), findsOneWidget);
      expect(find.byType(CarouselSection), findsNothing);
      final top = tester
          .getTopLeft(
            find.byKey(const ValueKey('content-detail-details-section')),
          )
          .dy;
      expect(top, inInclusiveRange(kToolbarHeight, kToolbarHeight + 1));
      final movieSynopsis = find.byKey(const ValueKey('movie-detail-synopsis'));
      expect(tester.widget<Text>(movieSynopsis).maxLines, 3);
      await tester.tap(find.text('Relacionado'));
      await tester.pumpAndSettle();
      expect(find.byType(MovieDetailsPanel), findsNothing);
      expect(find.text('Mais como este'), findsOneWidget);
      expect(find.text('Sugestões para você'), findsOneWidget);
      expect(find.text('Novidades para você'), findsOneWidget);
      expect(find.text('Em destaque'), findsNothing);
      expect(find.text('Continue explorando'), findsNothing);
      expect(find.byType(CarouselSection), findsNWidgets(5));
      expect(find.byType(GridView), findsNothing);
      await tester.tap(find.text('Detalhes'));
      await tester.pumpAndSettle();
      expect(find.byType(MovieDetailsPanel), findsOneWidget);
      expect(find.byType(CarouselSection), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  for (final withSeason in [true, false]) {
    testWidgets(
      'series recommendations follow episodes (season: $withSeason)',
      (tester) async {
        final series = ContentDetail(
          id: 'series',
          title: 'Série atual',
          type: 'series',
          heroImageUrl: '',
          thumbnailUrl: '',
          synopsis: 'Sinopse.',
          releaseYear: 2026,
          isPremium: false,
          genres: const ['Drama'],
          seasons: withSeason
              ? const [
                  ContentSeason(
                    id: 'season',
                    title: 'Temporada 1',
                    releaseYear: 2026,
                    episodes: [
                      ContentEpisode(
                        id: 'ep1',
                        number: 1,
                        title: 'Piloto',
                        synopsis: '',
                        durationMinutes: 30,
                        thumbnailUrl: '',
                      ),
                    ],
                  ),
                ]
              : const [],
        );
        final router = GoRouter(
          initialLocation: '/content/series',
          routes: [
            GoRoute(
              path: '/content/:id',
              builder: (context, state) =>
                  state.pathParameters['id'] == 'series'
                  ? const ContentDetailPage(contentId: 'series')
                  : Scaffold(
                      body: Text('Destino: ${state.pathParameters['id']}'),
                    ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              catalogTrendingProvider.overrideWith((ref) async => const []),
              catalogNewReleasesProvider.overrideWith(
                (ref) async => const [
                  ContentCard(
                    id: 'new-series',
                    title: 'Nova série',
                    type: 'series',
                    thumbnailUrl: '',
                    releaseYear: 2026,
                    isPremium: false,
                  ),
                ],
              ),
              contentDetailProvider.overrideWith((ref, id) async => series),
              watchlistControllerProvider.overrideWith(
                () => _FakeWatchlistController(),
              ),
              catalogSeriesProvider.overrideWith(
                (ref) async => const [
                  ContentCard(
                    id: 'similar',
                    title: 'Série parecida',
                    type: 'series',
                    thumbnailUrl: '',
                    releaseYear: 2026,
                    isPremium: false,
                    genres: ['Drama'],
                  ),
                  ContentCard(
                    id: 'other',
                    title: 'Outro tema',
                    type: 'series',
                    thumbnailUrl: '',
                    releaseYear: 2026,
                    isPremium: false,
                    genres: ['Comédia'],
                  ),
                ],
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Séries semelhantes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Séries semelhantes'), findsOneWidget);
        expect(find.text('Sugestões para você'), findsOneWidget);
        expect(find.text('Novidades para você'), findsOneWidget);
        expect(find.text('Em destaque'), findsNothing);
        expect(find.text('Continue explorando'), findsNothing);
        expect(find.byType(CarouselSection), findsNWidgets(5));
        expect(find.byType(GridView), findsNothing);
        final shelves = tester.widgetList<ListView>(find.byType(ListView));
        expect(shelves.length, 3);
        expect(
          shelves.every((list) => list.scrollDirection == Axis.horizontal),
          isTrue,
        );
        expect(find.text('Série parecida'), findsWidgets);
        expect(find.text('Outro tema'), findsWidgets);
        if (withSeason) {
          final episodes = tester.getRect(
            find.byKey(const ValueKey('content-detail-episodes-section')),
          );
          final recommendations = tester.getRect(
            find.byKey(const ValueKey('content-detail-series-recommendations')),
          );
          expect(recommendations.top - episodes.bottom, closeTo(24, 1));
        } else {
          expect(find.text('Episódios ainda não disponíveis.'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('content-detail-episodes-section')),
            findsOneWidget,
          );
        }
        final recommendationCard = find.ancestor(
          of: find.text('Série parecida').first,
          matching: find.byType(ChannelPosterCard),
        );
        await tester.ensureVisible(recommendationCard);
        await tester.pumpAndSettle();
        await tester.tap(recommendationCard);
        await tester.pumpAndSettle();
        expect(find.text('Destino: similar'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final systemBack in [false, true]) {
    testWidgets(
      'return goes directly home after several programs (system: $systemBack)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = GoRouter(
          initialLocation: '/main',
          routes: [
            GoRoute(
              path: '/main',
              builder: (_, _) => const Scaffold(body: Text('HOME')),
            ),
            GoRoute(
              path: '/content/:id',
              builder: (_, state) =>
                  ContentDetailPage(contentId: state.pathParameters['id']!),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              contentDetailProvider.overrideWith(
                (ref, id) async => ContentDetail(
                  id: id,
                  title: 'Programa $id',
                  type: 'series',
                  heroImageUrl: '',
                  thumbnailUrl: '',
                  synopsis: 'Sinopse do programa.',
                  releaseYear: 2026,
                  isPremium: false,
                  genres: const ['Drama'],
                ),
              ),
              watchlistControllerProvider.overrideWith(
                () => _FakeWatchlistController(),
              ),
              catalogTrendingProvider.overrideWith((ref) async => const []),
              catalogNewReleasesProvider.overrideWith((ref) async => const []),
              catalogSeriesProvider.overrideWith(
                (ref) async => ['a', 'b', 'c', 'd']
                    .map(
                      (id) => ContentCard(
                        id: id,
                        title: 'Programa $id',
                        type: 'series',
                        thumbnailUrl: '',
                        releaseYear: 2026,
                        isPremium: false,
                        genres: const ['Drama'],
                      ),
                    )
                    .toList(),
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.dark(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        router.push<void>('/content/a');
        await tester.pumpAndSettle();
        for (final id in ['b', 'c', 'd']) {
          await tester.scrollUntilVisible(
            find.text('Séries semelhantes'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final card = find
              .byWidgetPredicate(
                (widget) => widget is ContentCardWidget && widget.card.id == id,
              )
              .first;
          await Scrollable.ensureVisible(tester.element(card), alignment: .3);
          await tester.pumpAndSettle();
          final poster = find.descendant(
            of: card,
            matching: find.byKey(const ValueKey('channel-poster-card')),
          );
          await tester.tap(poster);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/content/$id');
          expect(
            router.routerDelegate.currentConfiguration.matches,
            hasLength(2),
          );
        }
        if (systemBack) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byTooltip('Voltar'));
        }
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/main');
        expect(find.text('HOME').hitTestable(), findsOneWidget);
        expect(router.canPop(), isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'player returns to the directly opened program and hero returns home',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/content/direct',
        routes: [
          GoRoute(
            path: '/main',
            builder: (_, _) => const Scaffold(body: Text('HOME')),
          ),
          GoRoute(
            path: '/content/:id',
            builder: (_, state) =>
                ContentDetailPage(contentId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/player/:id',
            builder: (_, _) => Scaffold(
              appBar: AppBar(leading: const BackButton()),
              body: const Text('PLAYER'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentDetailProvider.overrideWith((ref, id) async => _detail),
            watchlistControllerProvider.overrideWith(
              () => _FakeWatchlistController(),
            ),
            catalogTrendingProvider.overrideWith((ref) async => const []),
            catalogNewReleasesProvider.overrideWith((ref) async => const []),
            catalogMoviesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp.router(
            theme: AppTheme.dark(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('content-detail-primary-action')),
      );
      await tester.pumpAndSettle();
      expect(find.text('PLAYER'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/content/direct');
      expect(find.byType(ContentDetailPage), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
