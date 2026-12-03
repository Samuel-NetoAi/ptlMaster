import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/content_tag.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/content_detail_page.dart';
import 'package:apptvsim/features/home/presentation/pages/home_tab.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:apptvsim/features/home/presentation/pages/watchlist_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/presentation/widgets/animated_progress_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jerusaCard = ContentCard(
  id: 's1',
  title: 'Jerusa Defende',
  type: 'series',
  thumbnailUrl: '',
  releaseYear: 2025,
  isPremium: false,
);

const _horizonteCard = ContentCard(
  id: 'mv1',
  title: 'Horizonte em Chamas',
  type: 'movie',
  thumbnailUrl: '',
  releaseYear: 2024,
  isPremium: false,
);

const _origemCard = ContentCard(
  id: 'mv2',
  title: 'Origem do Amanhã',
  type: 'movie',
  thumbnailUrl: 'asset:assets/images/Capas-02.png',
  releaseYear: 2025,
  isPremium: false,
  genres: ['Drama'],
);

const _jerusaDetail = ContentDetail(
  id: 's1',
  title: 'Jerusa Defende',
  type: 'series',
  // asset: (não vazio) — CatalogArtwork cai pro _FallbackThumbnail com o
  // título como texto quando a url é vazia, duplicando o "Jerusa Defende"
  // que já aparece no headline e quebrando o find.text(findsOneWidget).
  heroImageUrl: 'asset:assets/images/Capas-04.png',
  thumbnailUrl: 'asset:assets/images/Capas-04.png',
  synopsis: 'Uma advogada enfrenta casos públicos cada vez mais delicados.',
  releaseYear: 2025,
  isPremium: false,
  genres: ['Jurídico'],
  seasons: [
    ContentSeason(
      id: 's1-t1',
      title: 'Temporada 1',
      releaseYear: 2024,
      episodes: [
        ContentEpisode(
          id: 's1-t1-e1',
          number: 1,
          title: 'Novos inimigos',
          synopsis: 'O caso que abre a temporada.',
          durationMinutes: 51,
          thumbnailUrl: '',
        ),
      ],
    ),
    ContentSeason(
      id: 's1-t2',
      title: 'Temporada 2',
      releaseYear: 2025,
      episodes: [
        ContentEpisode(
          id: 's1-t2-e1',
          number: 1,
          title: 'Um novo caso',
          synopsis: 'A investigação recomeça.',
          durationMinutes: 48,
          thumbnailUrl: '',
        ),
      ],
    ),
  ],
);

const _horizonteDetail = ContentDetail(
  id: 'mv1',
  title: 'Horizonte em Chamas',
  type: 'movie',
  heroImageUrl: 'asset:assets/images/Capas-01.png',
  thumbnailUrl: 'asset:assets/images/Capas-01.png',
  synopsis: 'Um grupo tenta reconstruir a própria cidade.',
  releaseYear: 2024,
  isPremium: false,
  genres: ['Drama'],
);

/// Duplica o estado em memória, sem tocar em [WatchlistRepository]
/// (que hidrata via rede) — isola o teste do backend, igual a um dublê.
class _FakeWatchlistController extends WatchlistController {
  _FakeWatchlistController(this._entries);

  final List<WatchlistEntry> _entries;

  @override
  Future<List<WatchlistEntry>> build() async => _entries;
}

void main() {
  setUpAll(ApiClient.init);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    await SearchHistoryStorage.instance.clear();
  });

  Future<void> pumpPortraitApp(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(child);
  }

  /// Deixa I/O real (dio) resolver de verdade. `tester.pump(duration)` sozinho
  /// só avança timers "fake" — futures de socket real ficam pendentes pra
  /// sempre dentro da zona fake-time dos testes de widget, mesmo esperando
  /// bastante tempo fake. `runAsync` roda o callback fora dessa zona.
  Future<void> settleRealAsync(
    WidgetTester tester, {
    Duration wait = const Duration(milliseconds: 500),
  }) async {
    await tester.runAsync(() => Future<void>.delayed(wait));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('abre detalhe de serie com temporadas e episodios', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        contentDetailProvider('s1').overrideWith((ref) async => _jerusaDetail),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const ContentDetailPage(contentId: 's1'),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Jerusa Defende'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('EPISÓDIOS'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('EPISÓDIOS'), findsOneWidget);
    expect(find.text('Temporada 1 (1 episódios)'), findsOneWidget);
    expect(find.text('Temporada 2 (1 episódios)'), findsOneWidget);
    expect(find.text('1. Novos inimigos'), findsOneWidget);

    await tester.tap(find.text('Temporada 2 (1 episódios)'));
    await tester.pump();

    expect(find.text('1. Um novo caso'), findsOneWidget);
    expect(find.text('1. Novos inimigos'), findsNothing);
  });

  testWidgets('abre detalhe de filme sem listar episodios', (tester) async {
    final container = ProviderContainer(
      overrides: [
        catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
        contentDetailProvider(
          'mv1',
        ).overrideWith((ref) async => _horizonteDetail),
        catalogMoviesProvider.overrideWith(
          (ref) async => [_horizonteCard, _origemCard],
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const ContentDetailPage(contentId: 'mv1'),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Horizonte em Chamas'), findsOneWidget);
    expect(find.text('Assistir agora'), findsOneWidget);
    expect(find.text('Temporadas'), findsNothing);
    expect(find.text('Episódios'), findsNothing);

    final hero = find.byKey(const ValueKey('content-detail-hero'));
    expect(tester.getSize(hero).height, 560);

    await tester.ensureVisible(find.text('Relacionado'));
    await tester.tap(find.text('Relacionado'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mais como este'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    expect(find.text('Mais como este'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('content-detail-movie-recommendations')),
      findsOneWidget,
    );
  });

  testWidgets('hero de detalhe ocupa a maior parte do viewport mobile', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = ProviderContainer(
      overrides: [
        catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        contentDetailProvider('s1').overrideWith((ref) async => _jerusaDetail),
        watchlistControllerProvider.overrideWith(
          () => _FakeWatchlistController(const []),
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
    await tester.pump(const Duration(milliseconds: 600));

    final hero = find.byKey(const ValueKey('content-detail-hero'));
    final primaryAction = find.byKey(
      const ValueKey('content-detail-primary-action'),
    );
    expect(tester.getSize(hero).height, closeTo(510.9, 0.1));
    expect(tester.getSize(primaryAction).width, closeTo(361, 0.1));
    expect(
      tester
          .widget<Opacity>(
            find.byKey(const ValueKey('content-detail-hero-details')),
          )
          .opacity,
      1,
    );
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
    await tester.pump();

    expect(
      tester
          .widget<Opacity>(
            find.byKey(const ValueKey('content-detail-hero-details')),
          )
          .opacity,
      lessThan(0.1),
    );
    expect(find.text('Minha lista'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home segue a ordem-base e renderiza continuar assistindo', (
    tester,
  ) async {
    // Providers mockados diretamente — evita depender de fallback de rede
    // real (que não resolve dentro da zona fake-time do teste de widget) e
    // evita o MainShellPage completo (a aba Explorar dispara retry de rede
    // próprio, deixando timers pendentes no fim do teste).
    final container = ProviderContainer(
      overrides: [
        catalogEditorialShelvesProvider.overrideWith((ref) async => []),
        catalogHomeTagsProvider.overrideWith((ref) async => <ContentTag>[]),
        catalogTrendingProvider.overrideWith((ref) async => [_jerusaCard]),
        catalogNewReleasesProvider.overrideWith((ref) async => [_jerusaCard]),
        catalogMoviesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogSeriesProvider.overrideWith((ref) async => [_jerusaCard]),
        catalogDocumentariesProvider.overrideWith(
          (ref) async => <ContentCard>[],
        ),
        continueWatchingProvider.overrideWith(
          (ref) async => const [
            ProgressEntry(
              contentId: 's1',
              title: 'Jerusa Defende',
              thumbnailUrl: '',
              progressPercent: 0.4,
            ),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: HomeTab(onLibraryTap: () {}, onDtvTap: () {}),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Continue assistindo'), findsOneWidget);
    expect(find.byKey(const ValueKey('channel-top-ten-title')), findsNothing);
    expect(find.text('Exclusivos da TV Sim'), findsNothing);
    expect(find.text('Minha lista'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Novidades'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getTopLeft(find.text('Continue assistindo')).dy,
      lessThan(tester.getTopLeft(find.text('Novidades')).dy),
    );
    expect(find.text('Destaques da TV Sim'), findsNothing);
    expect(find.text('Séries e programas'), findsNothing);
  });

  testWidgets('busca funciona com 1 caractere e agrupa resultados por tipo', (
    tester,
  ) async {
    await pumpPortraitApp(
      tester,
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(
            onDtvTap: () {},
            searchOverride: (_) async => const [_jerusaCard],
          ),
        ),
      ),
    );

    await settleRealAsync(tester, wait: const Duration(milliseconds: 200));

    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), 'j');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Séries'), findsOneWidget);
    final result = find.byKey(const ValueKey('search-result-s1'));
    expect(result, findsOneWidget);
  });

  testWidgets(
    'botão de busca por voz existe e não derruba a tela sem reconhecimento disponível',
    (tester) async {
      await pumpPortraitApp(
        tester,
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: SearchPage(
              onDtvTap: () {},
              searchOverride: (_) async => const <ContentCard>[],
            ),
          ),
        ),
      );

      await settleRealAsync(tester, wait: const Duration(milliseconds: 200));

      final micButton = find.byKey(const ValueKey('search-voice-toggle'));
      expect(micButton, findsOneWidget);

      // Sem canal de plataforma nativo no ambiente de teste, o controller
      // trata como "indisponível" (ver VoiceSearchController._ensureInitialized)
      // em vez de propagar exceção.
      await tester.runAsync(() async {
        await tester.tap(micButton);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.text(
          'Busca por voz indisponível — verifique a permissão de microfone.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Dispensa o snackbar antes do fim do teste — evita que o timer de
      // auto-esconder fique pendente na desmontagem (mesma classe de
      // problema que _loadDiscovery()/Dio já lida com via settleRealAsync).
      ScaffoldMessenger.of(
        tester.element(find.byType(Scaffold).first),
      ).hideCurrentSnackBar();
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('busca sem resultados mostra estado vazio', (tester) async {
    await pumpPortraitApp(
      tester,
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(
            onDtvTap: () {},
            searchOverride: (_) async => const <ContentCard>[],
          ),
        ),
      ),
    );

    await settleRealAsync(tester, wait: const Duration(milliseconds: 200));

    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), 'zzzz');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Nenhum resultado encontrado'), findsOneWidget);
  });

  testWidgets('historico recente aparece salvo localmente', (tester) async {
    await SearchHistoryStorage.instance.saveSearch('Arquivo Delta');
    await SearchHistoryStorage.instance.saveSearch('Jerusa');

    await pumpPortraitApp(
      tester,
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(onDtvTap: () {}),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Buscas recentes'), findsOneWidget);
    expect(find.text('Jerusa'), findsOneWidget);
    expect(find.text('Arquivo Delta'), findsOneWidget);
  });

  testWidgets('permite limpar buscas recentes', (tester) async {
    await SearchHistoryStorage.instance.saveSearch('Arquivo Delta');
    await SearchHistoryStorage.instance.saveSearch('Jerusa');

    await pumpPortraitApp(
      tester,
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(onDtvTap: () {}),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Limpar'), findsOneWidget);
    await tester.tap(find.text('Limpar'));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Jerusa'), findsNothing);
    expect(find.text('Arquivo Delta'), findsNothing);
    expect(find.text('Buscas recentes'), findsNothing);
    expect(find.text('Programas recomendados'), findsOneWidget);
  });

  testWidgets('watchlist mostra empty state quando vazia', (tester) async {
    final container = ProviderContainer(
      overrides: [
        // Um catálogo populado não pode ser tratado como lista de favoritos.
        catalogTrendingProvider.overrideWith(
          (ref) async => <ContentCard>[_jerusaCard, _horizonteCard],
        ),
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        continueWatchingProvider.overrideWith((ref) async => <ProgressEntry>[]),
        watchlistControllerProvider.overrideWith(
          () => _FakeWatchlistController(const []),
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: WatchlistPage(onDtvTap: () {})),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Conteúdos favoritados'), findsOneWidget);
    expect(
      find.text('Você ainda não favoritou nenhum conteúdo.'),
      findsOneWidget,
    );
    expect(find.text('Jerusa Defende'), findsNothing);
    expect(find.text('Horizonte em Chamas'), findsNothing);
    expect(find.text('Canais'), findsNothing);
  });

  testWidgets('favoritos usam prateleira de pôsteres igual à Home', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        continueWatchingProvider.overrideWith((ref) async => <ProgressEntry>[]),
        watchlistControllerProvider.overrideWith(
          () => _FakeWatchlistController(const [
            WatchlistEntry(
              id: 'favorite-jerusa',
              contentId: 's1',
              addedAt: null,
              content: _jerusaCard,
            ),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: WatchlistPage(onDtvTap: () {})),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    final featuredCard = find.byKey(const ValueKey('library-featured-card-s1'));
    final size = tester.getSize(featuredCard);
    expect(
      find.byKey(const ValueKey('library-featured-carousel')),
      findsOneWidget,
    );
    expect(size.width, lessThan(size.height));
    expect(size.width, 110);
  });

  testWidgets('continuar assistindo usa pôster vertical com progresso', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        continueWatchingProvider.overrideWith(
          (ref) async => const <ProgressEntry>[
            ProgressEntry(
              contentId: 's1',
              title: 'Jerusa Defende',
              thumbnailUrl: '',
              progressPercent: 0.42,
              positionSeconds: 600,
              seasonNumber: 1,
              episodeNumber: 2,
            ),
          ],
        ),
        watchlistControllerProvider.overrideWith(
          () => _FakeWatchlistController(const []),
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: WatchlistPage(onDtvTap: () {})),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Canais'), findsNothing);
    final progressBar = find.byType(AnimatedProgressBar);
    expect(progressBar, findsOneWidget);
    expect(
      tester.widget<AnimatedProgressBar>(progressBar).color,
      AppChromeColors.watchedProgress,
    );
    expect(
      find.byKey(const ValueKey('library-continue-carousel')),
      findsOneWidget,
    );
    final continueCard = find.byKey(const ValueKey('library-continue-card-s1'));
    final continueCardSize = tester.getSize(continueCard);
    expect(continueCardSize.width, lessThan(continueCardSize.height));
    expect(continueCardSize.width, 110);
    expect(find.text('S01 E02'), findsOneWidget);
    expect(find.text('42%'), findsNothing);
  });

  testWidgets(
    'Home limita temas, exige quatro títulos e Ver mais preserva catálogo completo',
    (tester) async {
      final cards = List.generate(
        23,
        (i) => ContentCard(
          id: 'movie-$i',
          title: 'Filme $i',
          type: 'movie',
          thumbnailUrl: '',
          releaseYear: 2026,
          isPremium: false,
          genres: [
            i < 11
                ? 'Ação'
                : i < 19
                ? 'Comédia'
                : 'Drama',
            if (i < 3) 'Raro',
          ],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          catalogEditorialShelvesProvider.overrideWith((ref) async => []),
          catalogHomeTagsProvider.overrideWith((ref) async => <ContentTag>[]),
          catalogTrendingProvider.overrideWith((ref) async => cards),
          catalogNewReleasesProvider.overrideWith(
            (ref) async => <ContentCard>[],
          ),
          catalogMoviesProvider.overrideWith((ref) async => cards),
          catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
          catalogDocumentariesProvider.overrideWith(
            (ref) async => <ContentCard>[],
          ),
          continueWatchingProvider.overrideWith(
            (ref) async => <ProgressEntry>[],
          ),
          watchlistControllerProvider.overrideWith(
            () => _FakeWatchlistController(const []),
          ),
        ],
      );
      addTearDown(container.dispose);
      await pumpPortraitApp(
        tester,
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: HomeTab(onLibraryTap: () {}, onDtvTap: () {}),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      final shelves = tester
          .widgetList<GridSection>(find.byType(GridSection))
          .toList();
      expect(shelves.map((shelf) => shelf.title), [
        'Destaques da TV Sim',
        'Comédia',
        'Drama',
      ]);
      expect(shelves.every((shelf) => shelf.visibleItemCount == 8), true);
      expect(find.text('Continue assistindo'), findsNothing);
      shelves.first.onSeeAll!();
      await tester.pumpAndSettle();
      final grid = tester.widget<GridView>(
        find.byKey(const ValueKey('category-content-grid')),
      );
      expect(grid.childrenDelegate.estimatedChildCount, 23);
    },
  );

  testWidgets('Minha lista permanece fora da Home de descoberta', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        catalogEditorialShelvesProvider.overrideWith((ref) async => []),
        catalogHomeTagsProvider.overrideWith((ref) async => <ContentTag>[]),
        catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogMoviesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogDocumentariesProvider.overrideWith(
          (ref) async => <ContentCard>[],
        ),
        continueWatchingProvider.overrideWith((ref) async => <ProgressEntry>[]),
        watchlistControllerProvider.overrideWith(
          () => _FakeWatchlistController(const [
            WatchlistEntry(
              id: 's1',
              contentId: 's1',
              addedAt: null,
              content: _jerusaCard,
            ),
            WatchlistEntry(
              id: 'mv1',
              contentId: 'mv1',
              addedAt: null,
              content: _horizonteCard,
            ),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await pumpPortraitApp(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: HomeTab(onLibraryTap: () {}, onDtvTap: () {}),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Minha lista'), findsNothing);
    expect(find.text('Jerusa Defende'), findsNothing);
  });
}
