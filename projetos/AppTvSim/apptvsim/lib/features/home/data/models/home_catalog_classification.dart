import 'content_card.dart';

/// Uma prateleira editorial pode conter vários tipos. A ordem vem da API.
class CatalogShelf {
  const CatalogShelf({
    required this.id,
    required this.title,
    required this.items,
    this.isVisible = true,
    this.homeRole = 'theme',
  });
  final String id;
  final String title;
  final List<ContentCard> items;
  final bool isVisible;
  final String homeRole;

  factory CatalogShelf.fromJson(Map<String, dynamic> json) {
    final category = json['category'] as Map<String, dynamic>;
    return CatalogShelf(
      id: category['slug'] as String,
      title: category['name'] as String,
      homeRole: category['home_role'] as String? ?? 'theme',
      items: HomeCatalogClassification.unique(
        (json['items'] as List).map(
          (item) => ContentCard.fromJson(item as Map<String, dynamic>),
        ),
      ),
    );
  }
}

/// Só classifica pelos metadados informados no cadastro, nunca pelo título.
abstract final class HomeCatalogClassification {
  static const vodTypes = {'movie', 'series', 'miniseries', 'doc'};

  static bool matchesType(String type, String? filter) =>
      filter == null ||
      type == filter ||
      (filter == 'series' && type == 'miniseries');

  static String key(String value) {
    var result = value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    const accents = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
    };
    for (final entry in accents.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }

  static List<ContentCard> unique(Iterable<ContentCard> cards) {
    final seen = <String>{};
    return cards
        .where(
          (card) =>
              vodTypes.contains(card.type) &&
              card.id.trim().isNotEmpty &&
              seen.add(card.id),
        )
        .toList();
  }

  static List<CatalogShelf> automatic(Iterable<ContentCard> cards) {
    final catalog = unique(cards);
    final shelves = <CatalogShelf>[];
    for (final group in const [
      (type: 'movie', title: 'Filmes'),
      (type: 'series', title: 'Séries e programas'),
      (type: 'doc', title: 'Documentários'),
    ]) {
      final items = catalog
          .where((card) => matchesType(card.type, group.type))
          .toList();
      if (items.isNotEmpty) {
        shelves.add(
          CatalogShelf(
            id: 'type:${group.type}',
            title: group.title,
            homeRole: 'navigation',
            items: items,
          ),
        );
      }
    }
    final genres = <String, String>{};
    for (final card in catalog) {
      for (final genre in card.genres) {
        final normalized = key(genre);
        if (normalized.isNotEmpty) {
          genres.putIfAbsent(
            normalized,
            () => genre.trim().replaceAll(RegExp(r'\s+'), ' '),
          );
        }
      }
    }
    final ordered = genres.keys.toList()..sort();
    for (final genre in ordered) {
      shelves.add(
        CatalogShelf(
          id: 'genre:$genre',
          title: genres[genre]!,
          items: catalog
              .where((card) => card.genres.any((value) => key(value) == genre))
              .toList(),
        ),
      );
    }
    return shelves;
  }

  /// Seleciona as linhas da Home sem alterar a classificação do catálogo.
  /// Jaccard compara conjuntos completos: uma categoria pequena dentro de
  /// outra ampla não é descartada apenas por conter títulos em comum.
  static List<CatalogShelf> forHome(
    List<CatalogShelf> shelves, {
    int? previewLimit,
  }) {
    final selected = <CatalogShelf>[];
    final selections = <Set<String>>[];
    final previews = <Set<String>>[];
    for (final shelf in shelves) {
      final ids = shelf.items.map((item) => item.id).toSet();
      if (ids.isEmpty) {
        continue;
      }
      bool similar(Set<String> first, Set<String> second) =>
          first.intersection(second).length / first.union(second).length >= 0.8;
      final preview = shelf.items
          .take(previewLimit ?? shelf.items.length)
          .map((item) => item.id)
          .toSet();
      final redundant =
          selections.any((previous) => similar(ids, previous)) ||
          (previewLimit != null &&
              previews.any((previous) => similar(preview, previous)));
      if (redundant) {
        continue;
      }
      selected.add(shelf);
      selections.add(ids);
      previews.add(preview);
    }
    return selected;
  }

  /// Editorias definem ordem e visibilidade. Nomes que correspondem a um
  /// tipo/gênero incorporam novos títulos elegíveis, mantendo seleção manual
  /// primeiro. Categorias especiais têm somente os vínculos cadastrados.
  static List<CatalogShelf> organize(
    Iterable<ContentCard> cards,
    List<CatalogShelf> editorial,
  ) {
    final automaticShelves = automatic([
      ...cards,
      ...editorial
          .where((shelf) => shelf.isVisible)
          .expand((shelf) => shelf.items),
    ]);
    final automaticByName = {
      for (final shelf in automaticShelves) key(shelf.title): shelf,
    };
    final hidden = editorial
        .where((shelf) => !shelf.isVisible)
        .map((shelf) => key(shelf.title))
        .toSet();
    final result = <CatalogShelf>[];
    final names = <String>{};
    for (final shelf in [...editorial, ...automaticShelves]) {
      final name = key(shelf.title);
      if (hidden.contains(name) || name.isEmpty || !names.add(name)) {
        continue;
      }
      final items = unique([...shelf.items, ...?automaticByName[name]?.items]);
      if (items.isEmpty) {
        continue;
      }
      result.add(
        CatalogShelf(
          id: shelf.id,
          title: shelf.title,
          items: items,
          homeRole: shelf.homeRole,
        ),
      );
    }
    return result;
  }
}
