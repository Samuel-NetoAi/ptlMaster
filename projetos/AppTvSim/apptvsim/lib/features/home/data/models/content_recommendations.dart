import 'content_card.dart';
import 'content_detail.dart';

/// Metadata affinity only: titles are never used to infer the same work.
class ContentRecommendations {
  ContentRecommendations(ContentDetail current, List<ContentCard> catalog) {
    final genres = current.genres
        .map(_normalize)
        .where((g) => g.isNotEmpty)
        .toSet();
    final director = _normalize(current.director ?? '');
    int score(ContentCard movie) =>
        movie.genres.map(_normalize).toSet().intersection(genres).length * 3 +
        (director.isNotEmpty && _normalize(movie.director ?? '') == director
            ? 6
            : 0);
    final seen = <String>{current.id};
    final candidates = catalog
        .where(
          (m) =>
              (current.isSeriesLike
                  ? m.isSeriesLike
                  : m.type == current.type) &&
              m.supportsNavigation &&
              seen.add(m.id),
        )
        .toList();
    candidates.sort((a, b) {
      final affinity = score(b).compareTo(score(a));
      if (affinity != 0) return affinity;
      final year = b.releaseYear.compareTo(a.releaseYear);
      return year != 0 ? year : a.id.compareTo(b.id);
    });
    similar = candidates.where((m) => score(m) > 0).take(12).toList();
    suggestions = candidates.where((m) => score(m) == 0).take(12).toList();
  }

  late final List<ContentCard> similar;
  late final List<ContentCard> suggestions;

  /// Preserve the release feed's order and keep the current content family.
  static List<ContentCard> newReleasesFor(
    ContentDetail current,
    List<ContentCard> releases,
  ) {
    final seen = <String>{current.id};
    return releases
        .where(
          (item) =>
              (current.isSeriesLike
                  ? item.isSeriesLike
                  : item.type == current.type) &&
              item.supportsNavigation &&
              seen.add(item.id),
        )
        .take(12)
        .toList();
  }

  static String _normalize(String value) => value.trim().toLowerCase();
}

class ContentRecommendationShelf {
  const ContentRecommendationShelf(this.title, this.items);
  final String title;
  final List<ContentCard> items;
}

/// Allocation is global across shelves. Repetition requires explicit sample mode;
/// the definitive selection never reuses an ID or recommends the current item.
class ContentRecommendationRows {
  ContentRecommendationRows(
    ContentDetail current,
    List<ContentCard> catalog, {
    List<ContentCard> releases = const [],
    List<ContentCard> featured = const [],
    bool allowSampleRepetition = false,
  }) {
    final affinity = ContentRecommendations(current, catalog);
    final used = <String>{current.id};
    final fallback = [...catalog, ...releases, ...featured];
    List<ContentCard> allocate(List<ContentCard> source) {
      final seen = <String>{current.id};
      List<ContentCard> eligible(List<ContentCard> candidates) => candidates
          .where(
            (item) =>
                (current.isSeriesLike
                    ? item.isSeriesLike
                    : item.type == current.type) &&
                item.supportsNavigation &&
                (allowSampleRepetition || !used.contains(item.id)) &&
                seen.add(item.id),
          )
          .take(12)
          .toList();
      var selected = eligible(source);
      if (allowSampleRepetition && selected.isEmpty) {
        selected = eligible(fallback);
      }
      used.addAll(selected.map((item) => item.id));
      return selected;
    }

    shelves = [
      ContentRecommendationShelf(
        current.isSeriesLike ? 'Séries semelhantes' : 'Mais como este',
        allocate(affinity.similar),
      ),
      ContentRecommendationShelf(
        'Sugestões para você',
        allocate(affinity.suggestions),
      ),
      ContentRecommendationShelf('Novidades para você', allocate(releases)),
      ContentRecommendationShelf('Em destaque', allocate(featured)),
      ContentRecommendationShelf(
        'Continue explorando',
        allocate(catalog.reversed.toList()),
      ),
    ];
  }

  late final List<ContentRecommendationShelf> shelves;
  bool get isNotEmpty => shelves.any((shelf) => shelf.items.isNotEmpty);
}
