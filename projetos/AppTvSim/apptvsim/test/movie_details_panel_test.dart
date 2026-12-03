import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/movie_details_metadata.dart';
import 'package:apptvsim/features/home/presentation/widgets/content_details_panel.dart';
import 'package:apptvsim/features/home/presentation/widgets/movie_details_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const movie = ContentDetail(
  id: 'movie',
  title: 'Filme',
  type: 'movie',
  heroImageUrl: '',
  thumbnailUrl: '',
  synopsis: 'Sinopse',
  releaseYear: 2026,
  isPremium: false,
  genres: [],
);

Widget subject(ContentDetail content, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ContentDetailTabs(
                hasEpisodesTab: false,
                hasRelatedTab: true,
                detailsSelected: true,
                onSelectDetails: (_) {},
              ),
              MovieDetailsPanel(
                content: content,
                synopsis: const Text('Sinopse'),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

void main() {
  test(
    'optional movie metadata supports credited people, technical information and sourced reviews',
    () {
      final content = ContentDetail.fromJson({
        'id': 'movie',
        'title': 'Filme',
        'type': 'movie',
        'synopsis': 'Sinopse',
        'release_year': 2026,
        'is_premium': false,
        'movie_details': {
          'cast': [
            {
              'name': 'Pessoa do elenco',
              'portrait_url': 'https://example.com/person.png',
            },
          ],
          'directors': [
            {'name': 'Pessoa da direção'},
          ],
          'technical_features': ['UHD'],
          'audio_languages': ['Português (Brasil)'],
          'subtitle_languages': ['English'],
          'review': {
            'score': 7.3,
            'source': 'Fonte cadastrada',
            'vote_count': 120,
          },
        },
      });
      expect(content.movieDetails.cast.single.name, 'Pessoa do elenco');
      expect(
        content.movieDetails.cast.single.portraitUrl,
        'https://example.com/person.png',
      );
      expect(content.movieDetails.directors.single.name, 'Pessoa da direção');
      expect(content.movieDetails.technicalFeatures, ['UHD']);
      expect(content.movieDetails.audioLanguages, ['Português (Brasil)']);
      expect(content.movieDetails.subtitleLanguages, ['English']);
      expect(content.movieDetails.review?.score, 7.3);
      expect(content.movieDetails.review?.voteCount, 120);
      expect(movie.movieDetails.cast, isEmpty);
      expect(movie.movieDetails.review, isNull);
    },
  );

  test('missing or invalid review metadata never creates a score', () {
    for (final value in [null, -1, 11, double.nan, '7.3']) {
      expect(
        MovieReviewSummary.tryFromJson({'score': value, 'source': 'Fonte'}),
        isNull,
      );
    }
    expect(MovieReviewSummary.tryFromJson({'score': 7.3}), isNull);
    expect(
      MovieReviewSummary.tryFromJson({
        'score': 7.3,
        'source': 'Fonte',
        'vote_count': -1,
      }),
      isNull,
    );
  });

  testWidgets(
    'sample layout has neutral portraits and no invented names or capabilities',
    (tester) async {
      await tester.pumpWidget(subject(movie));
      expect(find.text('Avaliações'), findsOneWidget);
      expect(find.text('Ainda não disponíveis'), findsOneWidget);
      expect(find.text('Elenco'), findsOneWidget);
      expect(find.text('Saiba mais'), findsOneWidget);
      expect(find.text('Idiomas do áudio'), findsOneWidget);
      expect(find.text('Idiomas das legendas'), findsOneWidget);
      expect(find.text('Nome a definir'), findsWidgets);
      expect(find.text('IMDb'), findsNothing);
      expect(find.text('UHD'), findsNothing);
      expect(find.byType(ClipOval), findsWidgets);
      for (final key in ['movie-people-Elenco', 'movie-people-Direção']) {
        expect(
          tester.widget<ListView>(find.byKey(ValueKey(key))).scrollDirection,
          Axis.horizontal,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('registered metadata replaces neutral placeholders', (
    tester,
  ) async {
    const populated = ContentDetail(
      id: 'movie',
      title: 'Filme',
      type: 'movie',
      heroImageUrl: '',
      thumbnailUrl: '',
      synopsis: 'Sinopse',
      releaseYear: 2026,
      isPremium: false,
      genres: [],
      movieDetails: MovieDetailsMetadata(
        cast: [MoviePerson(name: 'Pessoa do elenco')],
        directors: [MoviePerson(name: 'Pessoa da direção')],
        technicalFeatures: ['UHD'],
        audioLanguages: ['Português (Brasil)'],
        subtitleLanguages: ['English'],
        review: MovieReviewSummary(
          score: 7.3,
          source: 'Fonte cadastrada',
          voteCount: 120,
        ),
      ),
    );
    await tester.pumpWidget(subject(populated));
    expect(find.text('Pessoa do elenco'), findsOneWidget);
    expect(find.text('Pessoa da direção'), findsWidgets);
    expect(find.text('Nome a definir'), findsNothing);
    expect(find.text('Ainda não disponíveis'), findsNothing);
    expect(find.text('7,3 de 10'), findsOneWidget);
    expect(find.text('Fonte cadastrada'), findsOneWidget);
    expect(find.text('120 avaliações'), findsOneWidget);
    expect(find.text('UHD'), findsOneWidget);
    expect(find.text('Português (Brasil)'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movie structure and tabs fit 320 px with enlarged text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(subject(movie, textScale: 1.5));
    expect(find.text('Detalhes'), findsOneWidget);
    expect(find.text('Relacionado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
