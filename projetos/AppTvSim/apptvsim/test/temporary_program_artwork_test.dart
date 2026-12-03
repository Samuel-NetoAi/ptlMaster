import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/program_title_preview.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/temporary_program_artwork.dart';
import 'package:apptvsim/features/home/data/models/temporary_synopsis.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'official catalog keeps its synopsis and does not invent missing text',
    () {
      expect(
        TemporarySynopsis.resolve(
          'Assista aos episódios de Jerusa Defende.',
          contentId: TemporaryProgramArtwork.jerusaId,
        ),
        'Assista aos episódios de Jerusa Defende.',
      );
      expect(TemporarySynopsis.resolve('', episode: true), isEmpty);
    },
  );
  test(
    'programs preserve API artwork and use only confirmed local fallback',
    () {
      for (final pair in [
        (
          TemporaryProgramArtwork.jerusaId,
          TemporaryProgramArtwork.jerusaEpisodeId,
          'JERUSA DEFENDE EP1',
        ),
        (
          TemporaryProgramArtwork.teContoId,
          TemporaryProgramArtwork.teContoEpisodeId,
          'TE CONTO UAI EP1',
        ),
      ]) {
        final card = ContentCard.fromJson({
          'id': pair.$1,
          'title': pair.$3,
          'type': 'series',
          'release_year': 2026,
          'is_premium': false,
        });
        final episode = ContentEpisode.fromJson({
          'id': pair.$2,
          'title': 'EPISODIO 1',
          'number': 1,
          'synopsis': '',
          'duration_minutes': 35,
        });
        expect(card.thumbnailUrl, episode.thumbnailUrl);
        expect(card.title, pair.$3);
        expect(episode.id, pair.$2);
        expect(episode.title, 'EPISODIO 1');
      }
      expect(
        TemporaryProgramArtwork.resolve(TemporaryProgramArtwork.jerusaId, ''),
        'asset:assets/images/Capas-04.png',
      );
      expect(
        TemporaryProgramArtwork.resolve(TemporaryProgramArtwork.teContoId, ''),
        isEmpty,
      );
      for (final id in [
        TemporaryProgramArtwork.jerusaId,
        TemporaryProgramArtwork.teContoId,
      ]) {
        expect(
          TemporaryProgramArtwork.resolve(id, 'https://catalog/real.png'),
          'https://catalog/real.png',
        );
      }
      expect(
        TemporaryProgramArtwork.resolve('other', 'https://original/cover'),
        'https://original/cover',
      );
    },
  );

  test('home recognizes only inspected title art and prefers API wordmark', () {
    final data = <String, dynamic>{
      'id': TemporaryProgramArtwork.jerusaId,
      'title': 'JERUSA DEFENDE EP1',
      'type': 'series',
      'release_year': 2026,
      'is_premium': false,
    };
    expect(ContentCard.fromJson(data).titleEmbeddedInImage, isTrue);
    expect(ContentCard.fromJson(data).titleArtworkUrl, isNull);
    expect(
      ContentCard.fromJson(data).heroArtworkUrl,
      'asset:assets/images/Capas-04.png',
    );
    expect(
      ContentCard.fromJson({
        ...data,
        'thumbnail_url': 'https://catalog/frame.jpg',
      }).titleEmbeddedInImage,
      isFalse,
    );
    final withArt = ContentCard.fromJson({
      ...data,
      'title_artwork_url': 'https://catalog/wordmark.png',
    });
    expect(withArt.titleArtworkUrl, 'https://catalog/wordmark.png');
    expect(withArt.titleEmbeddedInImage, isFalse);
  });

  test('Jerusa title trial preserves catalog media and other programs', () {
    expect(ProgramTitlePreview.title('another-program', null), isNull);
    expect(
      ProgramTitlePreview.title(
        ProgramTitlePreview.jerusaId,
        'https://catalog/approved.png',
      ),
      'https://catalog/approved.png',
    );
    expect(
      ProgramTitlePreview.hero(
        ProgramTitlePreview.jerusaId,
        'https://catalog/photo.png',
        'https://catalog/approved.png',
      ),
      'https://catalog/photo.png',
    );
    final detail = ContentDetail.fromJson({
      'id': ProgramTitlePreview.jerusaId,
      'title': 'JERUSA DEFENDE EP1',
      'type': 'series',
      'hero_image_url': 'https://catalog/photo.png',
      'thumbnail_url': 'https://catalog/poster.png',
      'synopsis': '',
      'release_year': 2026,
      'is_premium': false,
    });
    expect(detail.titleArtworkUrl, isNull);
    expect(detail.heroImageUrl, 'https://catalog/photo.png');
    expect(detail.thumbnailUrl, 'https://catalog/poster.png');
    expect(detail.title, 'JERUSA DEFENDE EP1');
  });

  test(
    'Shark Tank trial keeps both catalog records separate and API priority',
    () {
      final cards = [
        for (final id in ProgramTitlePreview.sharkIds)
          ContentCard.fromJson({
            'id': id,
            'title': 'SHARK TANK $id',
            'type': 'series',
            'thumbnail_url': 'https://catalog/poster.jpg',
            'release_year': 2026,
            'is_premium': false,
          }),
      ];
      expect(cards.map((card) => card.id).toSet().length, 2);
      for (final card in cards) {
        expect(card.titleArtworkUrl, isNull);
        expect(card.heroArtworkUrl, 'https://catalog/poster.jpg');
        expect(card.thumbnailUrl, 'https://catalog/poster.jpg');
        expect(card.titleEmbeddedInImage, isFalse);
        expect(
          ProgramTitlePreview.title(card.id, 'https://catalog/title.png'),
          'https://catalog/title.png',
        );
        expect(
          ProgramTitlePreview.hero(
            card.id,
            'https://catalog/hero.jpg',
            'https://catalog/title.png',
          ),
          'https://catalog/hero.jpg',
        );
      }
    },
  );

  testWidgets('temporary covers render in poster and episode formats', (
    tester,
  ) async {
    for (final url in ['asset:assets/images/Capas-04.png']) {
      for (final size in [const Size(125, 180), const Size(180, 100)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: CatalogArtwork(
                url: url,
                width: size.width,
                height: size.height,
                title: 'Programa',
              ),
            ),
          ),
        );
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('CAPA PROVISÓRIA'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    }
  });
}
