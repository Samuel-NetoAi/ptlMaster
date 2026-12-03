import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/home_catalog_classification.dart';
import 'package:apptvsim/features/home/data/models/home_discovery_policy.dart';
import 'package:apptvsim/features/home/presentation/sources/home_data_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ContentCard card(
  int id, {
  String type = 'movie',
  List<String> genres = const ['Ação'],
}) => ContentCard(
  id: '$id',
  title: 'Título $id',
  type: type,
  genres: genres,
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
);

void main() {
  final catalog = List.generate(20, (i) => card(i));
  test(
    'papel editorial permanece após renomear e Hero limita três sem duplicar',
    () {
      final categories = [
        CatalogShelf(
          id: 'hero',
          title: 'Nome livre',
          homeRole: 'hero',
          items: [...catalog.reversed, catalog.first],
        ),
        CatalogShelf(
          id: 'featured',
          title: 'Outra seleção',
          homeRole: 'highlights',
          items: catalog.take(12).toList(),
        ),
      ];
      expect(
        HomeDiscoveryPolicy.hero(categories, catalog).map((card) => card.id),
        ['19', '18', '17'],
      );
      expect(HomeDiscoveryPolicy.highlights(categories, catalog).length, 12);
      expect(
        HomeDiscoveryPolicy.themes(
          catalog,
          categories,
        ).any((s) => s.id == 'hero' || s.id == 'featured'),
        false,
      );
    },
  );
  test(
    'novos títulos classificados ficam na navegação completa, sem corte aos oito',
    () {
      final input = [...catalog, card(20), card(21, type: 'miniseries')];
      final shelves = discoveryBrowseShelves(
        movies: AsyncData(input.take(21).toList()),
        series: AsyncData([input.last]),
        documentaries: const AsyncData([]),
        editorial: const AsyncData([]),
      );
      final movies = shelves.firstWhere((shelf) => shelf.title == 'Filmes');
      expect(movies.visibleItemCount, 8);
      expect(movies.data.value!.length, 21);
      expect(movies.data.value!.last.id, '20');
      expect(
        shelves
            .firstWhere((shelf) => shelf.title == 'Séries e programas')
            .data
            .value!
            .single
            .id,
        '21',
      );
    },
  );
  test(
    'Home usa Novidades e Destaques, deixa tipos como filtros e temas genéricos fora',
    () {
      final input = [
        ...catalog,
        card(21, type: 'series', genres: ['Programas']),
      ];
      final shelves = discoveryHomeShelves(
        movies: AsyncData(input),
        series: const AsyncData([]),
        documentaries: const AsyncData([]),
        recent: AsyncData([input.last]),
        editorial: const AsyncData([]),
        highlightsTitle: 'Destaques da TV Sim',
      );
      expect(shelves.take(2).map((s) => s.title), [
        'Novidades',
        'Destaques da TV Sim',
      ]);
      expect(
        shelves.any((s) => s.title == 'Filmes' || s.title == 'Programas'),
        false,
      );
      expect(shelves.first.visibleItemCount, 8);
      expect(HomeDiscoveryPolicy.themes(input, []).map((s) => s.title), [
        'Ação',
      ]);
    },
  );
  test('duas categorias grandes não podem repetir as oito capas iniciais', () {
    final common = catalog.take(8).toList();
    final rows = [
      CatalogShelf(
        id: 'first',
        title: 'Primeiro',
        items: [...common, ...catalog.skip(8).take(4)],
      ),
      CatalogShelf(
        id: 'second',
        title: 'Segundo',
        items: [...common, ...catalog.skip(12)],
      ),
    ];
    expect(HomeCatalogClassification.forHome(rows).length, 2);
    expect(HomeCatalogClassification.forHome(rows, previewLimit: 8).length, 1);
    expect(rows.last.items.length, 16);
  });

  test(
    'não fabrica título para preencher Hero e respeita categoria oculta',
    () {
      expect(HomeDiscoveryPolicy.hero([], [catalog.first]), [catalog.first]);
      expect(HomeDiscoveryPolicy.hero([], []), isEmpty);
      expect(
        HomeDiscoveryPolicy.hero(
          [
            CatalogShelf(
              id: 'hidden',
              title: 'Hero',
              homeRole: 'hero',
              isVisible: false,
              items: [catalog.last],
            ),
          ],
          [catalog.first],
        ),
        [catalog.first],
      );
    },
  );
}
