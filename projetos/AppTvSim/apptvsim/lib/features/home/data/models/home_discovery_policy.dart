import 'content_card.dart';
import 'home_catalog_classification.dart';

/// Política de apresentação, independente do tamanho do catálogo e de IDs.
abstract final class HomeDiscoveryPolicy {
  static const heroLimit = 3;
  static const continueLimit = 10;
  static const shelfLimit = 8;
  static const themeLimit = 2;
  static const themeMinimum = 4;
  static const genericCategories = {
    'filmes',
    'series',
    'series e programas',
    'programas',
    'programas completos',
    'documentarios',
    'minisseries',
  };

  static List<ContentCard> highlights(
    List<CatalogShelf> editorial,
    Iterable<ContentCard> catalog,
  ) {
    final active = editorial.where(
      (shelf) => shelf.isVisible && shelf.items.isNotEmpty,
    );
    final designated = active
        .where((shelf) => shelf.homeRole == 'highlights')
        .toList();
    if (designated.isNotEmpty) {
      return HomeCatalogClassification.unique(
        designated.expand((shelf) => shelf.items),
      );
    }
    // Compatibilidade: aproveita a primeira seleção editorial já cadastrada.
    // Sem curadoria cadastrada, usa o catálogo com rótulo neutro de destaque.
    final legacy = active.where((shelf) => shelf.homeRole == 'theme');
    return HomeCatalogClassification.unique(
      legacy.isNotEmpty ? legacy.first.items : catalog,
    );
  }

  static List<ContentCard> hero(
    List<CatalogShelf> editorial,
    Iterable<ContentCard> catalog,
  ) {
    final designated = editorial.where(
      (shelf) => shelf.isVisible && shelf.homeRole == 'hero',
    );
    final items = HomeCatalogClassification.unique(
      designated.expand((shelf) => shelf.items),
    );
    return (items.isNotEmpty ? items : highlights(editorial, catalog))
        .take(heroLimit)
        .toList();
  }

  static List<CatalogShelf> themes(
    Iterable<ContentCard> catalog,
    List<CatalogShelf> editorial,
  ) => HomeCatalogClassification.organize(catalog, editorial)
      .where(
        (shelf) =>
            shelf.homeRole == 'theme' &&
            !genericCategories.contains(
              HomeCatalogClassification.key(shelf.title),
            ),
      )
      .toList();
}
