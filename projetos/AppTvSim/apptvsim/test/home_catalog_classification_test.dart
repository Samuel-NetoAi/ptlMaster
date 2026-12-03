import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/home_catalog_classification.dart';
import 'package:apptvsim/features/home/presentation/sources/home_data_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ContentCard card(String id, String type, [List<String> genres = const []]) =>
    ContentCard(
      id: id,
      title: 'Título $id',
      type: type,
      genres: genres,
      thumbnailUrl: 'https://catalog/$id.webp',
      releaseYear: 2026,
      isPremium: false,
    );

void main() {
  final film = card('film', 'movie', ['Ação', 'Suspense', ' ação ']);
  final series = card('series', 'series', ['Drama']);
  final mini = card('mini', 'miniseries', ['Drama']);
  final doc = card('doc', 'doc');
  final short = card('short', 'short', ['Suspense']);
  List<String> ids(CatalogShelf shelf) => shelf.items.map((c) => c.id).toList();

  test('tipo real e múltiplos gêneros; sem duplicar dentro da seção', () {
    final shelves = HomeCatalogClassification.automatic([
      film,
      series,
      mini,
      doc,
      film,
      short,
    ]);
    expect(ids(shelves.firstWhere((s) => s.id == 'type:movie')), ['film']);
    expect(ids(shelves.firstWhere((s) => s.id == 'type:series')), [
      'series',
      'mini',
    ]);
    expect(ids(shelves.firstWhere((s) => s.id == 'type:doc')), ['doc']);
    expect(ids(shelves.firstWhere((s) => s.id == 'genre:acao')), ['film']);
    expect(ids(shelves.firstWhere((s) => s.id == 'genre:suspense')), ['film']);
    expect(shelves.expand((s) => s.items).any((c) => c.type == 'short'), false);
  });

  test(
    'não deduz tema pelo título e mantém conteúdo sem gênero no seu tipo',
    () {
      final unknown = card('unknown', 'other', ['Ação']);
      final unclassified = card('unclassified', 'movie', ['', '  ']);
      final shelves = HomeCatalogClassification.automatic([
        unclassified,
        unknown,
      ]);
      expect(shelves.map((s) => s.id), ['type:movie']);
      expect(ids(shelves.single), ['unclassified']);
      expect(HomeCatalogClassification.automatic([]), isEmpty);
    },
  );

  test(
    'editorias preservam ordem, sobreposição, deduplicação e isolamento de entrada',
    () {
      final input = [film, series];
      final editorial = [
        CatalogShelf(
          id: 'selection',
          title: 'Seleção da semana',
          items: [series, film, film],
        ),
        CatalogShelf(id: 'thriller', title: 'Suspense', items: [film]),
        const CatalogShelf(id: 'empty', title: 'Sem conteúdo', items: []),
      ];
      final result = HomeCatalogClassification.organize(input, editorial);
      expect(result.take(2).map((s) => s.id), ['selection', 'thriller']);
      expect(ids(result.first), ['series', 'film']);
      expect(result.where((s) => s.title == 'Suspense').length, 1);
      expect(result.any((s) => s.id == 'empty'), false);
      expect(input, [film, series]);
      expect(editorial.first.items.length, 3);
    },
  );

  test(
    'editoria de gênero incorpora novos títulos e pode ocultar a seção automática',
    () {
      final newFilm = card('new', 'movie', ['AÇÃO']);
      final input = [film, newFilm];
      final organized = HomeCatalogClassification.organize(input, [
        CatalogShelf(id: 'curated', title: 'Ação', items: [film]),
      ]);
      expect(ids(organized.first), ['film', 'new']);
      final hidden = HomeCatalogClassification.organize(input, [
        const CatalogShelf(
          id: 'hidden',
          title: 'Ação',
          items: [],
          isVisible: false,
        ),
      ]);
      expect(
        hidden.any(
          (shelf) => HomeCatalogClassification.key(shelf.title) == 'acao',
        ),
        false,
      );
      expect(hidden.any((shelf) => shelf.id == 'type:movie'), true);
    },
  );

  test(
    'Home suprime os mesmos programas mesmo com nome e ordem diferentes',
    () {
      final all = List.generate(8, (i) => card('$i', 'series', ['Programas']));
      final classification = HomeCatalogClassification.organize(all, []);
      expect(
        classification.map((s) => s.title),
        containsAll(['Séries e programas', 'Programas']),
      );
      final shown = HomeCatalogClassification.forHome(classification);
      expect(shown.map((s) => s.title), ['Séries e programas']);
      expect(
        HomeCatalogClassification.forHome([
          CatalogShelf(
            id: 'editorial',
            title: 'Seleção editorial',
            items: all.reversed.toList(),
          ),
          ...classification,
        ]).map((s) => s.id),
        ['editorial'],
      );
      expect(classification.last.items.length, 8);
    },
  );

  test(
    'Home reduz quase duplicação mas preserva recortes com variedade real',
    () {
      final all = List.generate(10, (i) => card('$i', 'movie'));
      final shown = HomeCatalogClassification.forHome([
        CatalogShelf(id: 'general', title: 'Filmes', items: all),
        CatalogShelf(
          id: 'similar',
          title: 'Outra linha',
          items: all.take(8).toList(),
        ),
        CatalogShelf(
          id: 'focused',
          title: 'Suspense',
          items: all.take(3).toList(),
        ),
        CatalogShelf(
          id: 'different',
          title: 'Aventura',
          items: [all[0], card('new', 'movie')],
        ),
      ]);
      expect(shown.map((s) => s.id), ['general', 'focused', 'different']);
      expect(shown.first.items.length, 10);
      expect(
        HomeCatalogClassification.forHome([
          CatalogShelf(id: 'one', title: 'Filmes', items: [film]),
          CatalogShelf(id: 'two', title: 'Ação', items: [film]),
        ]).length,
        1,
      );
    },
  );

  test('novos metadados entram na próxima classificação sem regra por ID', () {
    final first = HomeCatalogClassification.automatic([series]);
    expect(first.any((s) => s.id == 'genre:aventura'), false);
    final updated = HomeCatalogClassification.automatic([
      series,
      card('new', 'movie', ['Aventura']),
    ]);
    expect(ids(updated.firstWhere((s) => s.id == 'genre:aventura')), ['new']);
  });

  test('filtro de séries inclui minisséries; filme não admite série', () {
    expect(HomeCatalogClassification.matchesType('miniseries', 'series'), true);
    expect(HomeCatalogClassification.matchesType('series', 'movie'), false);
    expect(HomeCatalogClassification.matchesType('doc', null), true);
  });

  test('fonte usa dados reais também quando editorias falham', () {
    final shelves = classifiedHomeShelves(
      movies: AsyncData([film]),
      series: AsyncData([series, mini]),
      documentaries: AsyncData([doc]),
      editorial: AsyncError(Exception('offline'), StackTrace.current),
    );
    expect(shelves.first.title, 'Filmes');
    expect(shelves.first.data.value!.single, film);
    expect(shelves.any((s) => s.title == 'Suspense'), true);
  });
}
