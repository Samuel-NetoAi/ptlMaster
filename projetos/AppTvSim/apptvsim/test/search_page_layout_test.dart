import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/domain/search_catalog_source.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source implements SearchCatalogSource {
  @override
  String get id => 'layout-preview';
  @override
  bool get supportsContentNavigation => false;
  @override
  Future<List<ContentCard>> getSuggestions() async => [];
  @override
  Future<List<ContentCard>> getPopular() async => const [
    ContentCard(
      id: 'program',
      title: 'TE CONTO UAI — Uma conversa com um título bastante longo',
      type: 'series',
      thumbnailUrl: '',
      releaseYear: 2026,
      isPremium: false,
    ),
  ];
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => const [];
  @override
  Future<List<ContentCard>> search(String query) => getPopular();
}

class _RecentSource extends _Source {
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => const [
    ContentCard(
      id: 'novo-1',
      title: 'Programa novo',
      type: 'series',
      thumbnailUrl: '',
      releaseYear: 2026,
      isPremium: false,
    ),
  ];
}

class _CarouselSource extends _Source {
  @override
  bool get supportsContentNavigation => true;
  @override
  Future<List<ContentCard>> search(String query) async => [
    for (var i = 0; i < 6; i++)
      ContentCard(
        id: 'series-$i',
        title: 'Série $i',
        type: 'series',
        thumbnailUrl: '',
        releaseYear: 2026,
        isPremium: false,
      ),
    const ContentCard(
      id: 'movie',
      title: 'Filme',
      type: 'movie',
      thumbnailUrl: '',
      releaseYear: 2026,
      isPremium: false,
    ),
  ];
}

void main() {
  testWidgets('resultado Short abre o vídeo próprio e não a Hero Section', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => SearchPage(
            autofocus: false,
            showTopBar: false,
            catalogSource: _CarouselSource(),
            onDtvTap: () {},
            searchOverride: (_) async => const [
              ContentCard(
                id: 'cut-1',
                title: 'Corte',
                type: 'short',
                thumbnailUrl: '',
                releaseYear: 2026,
                isPremium: false,
              ),
            ],
          ),
        ),
        GoRoute(
          path: '/shorts/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Short ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/content/:id',
          builder: (_, _) => const Scaffold(body: Text('Hero Section')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'corte');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-result-cut-1')));
    await tester.pumpAndSettle();
    expect(find.text('Short cut-1'), findsOneWidget);
    expect(find.text('Hero Section'), findsNothing);
  });
  testWidgets('títulos novos substituem "Encontre o que assistir"', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> pump(SearchCatalogSource source) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(
            key: UniqueKey(),
            autofocus: false,
            showTopBar: false,
            catalogSource: source,
            onDtvTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(_RecentSource());
    expect(find.text('Títulos adicionados recentemente'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('search-recently-added-novo-1')),
      findsOneWidget,
    );
    expect(find.text('Encontre o que assistir'), findsNothing);

    // Sem novidade no último mês, a seção não aparece vazia.
    await pump(_Source());
    expect(find.text('Títulos adicionados recentemente'), findsNothing);
    expect(find.text('Programas recomendados'), findsOneWidget);
  });

  testWidgets(
    'narrow search preserves titles, history order and details action',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SearchHistoryStorage.instance.saveSearch(
        'Uma pesquisa recente com um nome muito longo para uma única linha',
        scope: 'layout-preview',
      );
      await tester.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(
            autofocus: false,
            showTopBar: false,
            catalogSource: _Source(),
            onDtvTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Buscas recentes')).dy,
        lessThan(tester.getTopLeft(find.text('Programas recomendados')).dy),
      );
      expect(
        find.text('TE CONTO UAI — Uma conversa com um título bastante longo'),
        findsWidgets,
      );
      expect(find.text('Série'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(
        find.byKey(const ValueKey('search-details-program')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'Te Conto Uai');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Resultados para "Te Conto Uai"'), findsOneWidget);
      final poster = find.byKey(const ValueKey('search-result-program'));
      expect(
        tester.getSize(poster).height,
        greaterThan(tester.getSize(poster).width),
      );
      expect(find.byTooltip('Limpar busca'), findsOneWidget);
      await tester.tap(find.byTooltip('Limpar busca'));
      await tester.pumpAndSettle();
      expect(find.text('Programas recomendados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'só texto digitado ativa carrosséis, com rolagem e destino corretos',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => SearchPage(
              autofocus: false,
              showTopBar: false,
              catalogSource: _CarouselSource(),
              onDtvTap: () {},
            ),
          ),
          GoRoute(
            path: '/content/:id',
            builder: (_, state) => Scaffold(
              body: Text('Selecionado: ${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      expect(find.text('Programas recomendados'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-results-carousels')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('search-details-program')),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 's');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('search-carousel-loading')),
        findsOneWidget,
      );
      expect(find.text('Programas recomendados'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('search-results-carousels')),
        findsOneWidget,
      );
      final shelves = find.byWidgetPredicate(
        (widget) =>
            widget is ListView && widget.scrollDirection == Axis.horizontal,
      );
      expect(shelves, findsNWidgets(2));
      await tester.drag(shelves.first, const Offset(-650, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('search-result-series-5')));
      await tester.pumpAndSettle();
      expect(find.text('Selecionado: series-5'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Limpar busca'));
      await tester.pumpAndSettle();
      expect(find.text('Programas recomendados'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-results-carousels')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
