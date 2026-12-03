import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/movie_recommendations.dart';
import 'package:flutter_test/flutter_test.dart';

ContentCard movie(
  String id, {
  String title = 'Outro título',
  List<String> genres = const [],
  String? director,
  String type = 'movie',
}) => ContentCard(
  id: id,
  title: title,
  type: type,
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
  genres: genres,
  director: director,
);

void main() {
  const current = ContentDetail(
    id: 'current',
    title: 'O Caminho',
    type: 'movie',
    heroImageUrl: '',
    thumbnailUrl: '',
    synopsis: '',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Drama'],
    director: 'Ana Silva',
  );

  test(
    'ranks metadata affinity, not shared title words; excludes self and duplicates',
    () {
      final result = MovieRecommendations(current, [
        movie('current', genres: ['Drama']),
        movie('name-only', title: 'O Caminho de Volta'),
        movie('genre', genres: [' drama ']),
        movie('director', director: ' ana silva '),
        movie('genre', genres: ['Drama']),
        movie('series', genres: ['Drama'], type: 'series'),
      ]);
      expect(result.similar.map((m) => m.id), ['director', 'genre']);
      expect(result.suggestions.map((m) => m.id), ['name-only']);
    },
  );

  test(
    'missing metadata falls back to suggestions without claiming similarity',
    () {
      final result = MovieRecommendations(current, [movie('a'), movie('b')]);
      expect(result.similar, isEmpty);
      expect(result.suggestions.map((m) => m.id), ['a', 'b']);
      expect(MovieRecommendations(current, []).suggestions, isEmpty);
    },
  );
}
