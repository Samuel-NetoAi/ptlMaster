import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/content_recommendations.dart';
import 'package:flutter_test/flutter_test.dart';

ContentCard card(
  String id, {
  String type = 'series',
  List<String> genres = const [],
  bool navigable = true,
}) => ContentCard(
  id: id,
  title: id,
  type: type,
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
  genres: genres,
  supportsNavigation: navigable,
);
const current = ContentDetail(
  id: 'current',
  title: 'Atual',
  type: 'series',
  heroImageUrl: '',
  thumbnailUrl: '',
  synopsis: '',
  releaseYear: 2026,
  isPremium: false,
  genres: ['Drama'],
);
void main() {
  test(
    'series include miniseries and exclude current, duplicates, films and unavailable items',
    () {
      final result = ContentRecommendations(current, [
        card('current', genres: ['Drama']),
        card('series', genres: [' drama ']),
        card('mini', type: 'miniseries', genres: ['Drama']),
        card('film', type: 'movie', genres: ['Drama']),
        card('series', genres: ['Drama']),
        card('unavailable', genres: ['Drama'], navigable: false),
        card('other', genres: ['Comédia']),
      ]);
      expect(result.similar.map((c) => c.id), ['mini', 'series']);
      expect(result.suggestions.map((c) => c.id), ['other']);
    },
  );
  test('other themes exclude similar overflow and rows are limited', () {
    final result = ContentRecommendations(current, [
      ...List.generate(15, (i) => card('drama-$i', genres: ['Drama'])),
      ...List.generate(15, (i) => card('comedy-$i', genres: ['Comédia'])),
    ]);
    expect(result.similar, hasLength(12));
    expect(result.suggestions, hasLength(12));
    expect(
      result.suggestions.every((c) => c.genres.contains('Comédia')),
      isTrue,
    );
    expect(ContentRecommendations(current, []).similar, isEmpty);
  });
  test(
    'release feed preserves order and filters current, duplicates and other types',
    () {
      final releases = ContentRecommendations.newReleasesFor(current, [
        card('current'),
        card('movie', type: 'movie'),
        card('second'),
        card('first', type: 'miniseries'),
        card('second'),
        card('unavailable', navigable: false),
      ]);
      expect(releases.map((c) => c.id), ['second', 'first']);
    },
  );
  test(
    'definitive allocation deduplicates across all five shelves by default',
    () {
      final catalog = [
        card('current'),
        ...List.generate(15, (i) => card('drama-$i', genres: ['Drama'])),
        ...List.generate(15, (i) => card('comedy-$i', genres: ['Comédia'])),
      ];
      final result = ContentRecommendationRows(
        current,
        catalog,
        releases: [card('drama-0'), card('new'), card('new')],
        featured: [card('new'), card('featured'), card('featured')],
      );
      expect(result.shelves, hasLength(5));
      expect(result.shelves.every((shelf) => shelf.items.isNotEmpty), isTrue);
      final ids = result.shelves
          .expand((shelf) => shelf.items)
          .map((c) => c.id)
          .toList();
      expect(ids.toSet().length, ids.length);
      expect(ids, isNot(contains('current')));
    },
  );
  test(
    'sample mode fills five shelves but never duplicates inside a shelf',
    () {
      final result = ContentRecommendationRows(current, [
        card('current'),
        card('sample'),
        card('sample'),
      ], allowSampleRepetition: true);
      expect(result.shelves, hasLength(5));
      for (final shelf in result.shelves) {
        expect(shelf.items.map((c) => c.id), ['sample']);
      }
      final definitive = ContentRecommendationRows(current, [card('sample')]);
      expect(definitive.shelves.expand((shelf) => shelf.items), hasLength(1));
      expect(ContentRecommendationRows(current, []).isNotEmpty, isFalse);
    },
  );
}
