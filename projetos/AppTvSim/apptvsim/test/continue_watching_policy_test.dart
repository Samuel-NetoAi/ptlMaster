import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:flutter_test/flutter_test.dart';

ContentEpisode episode(String id, int number) => ContentEpisode(
  id: id,
  number: number,
  title: id,
  synopsis: '',
  durationMinutes: 40,
  thumbnailUrl: '',
);

void main() {
  final detail = ContentDetail(
    id: 'program',
    title: 'Programa',
    type: 'series',
    heroImageUrl: '',
    thumbnailUrl: '',
    synopsis: '',
    releaseYear: 2026,
    isPremium: false,
    genres: [],
    seasons: [
      ContentSeason(
        id: 's1',
        number: 2,
        title: 'Temporada 2',
        releaseYear: 2026,
        episodes: [episode('first', 1), episode('second', 32)],
      ),
      ContentSeason(
        id: 's2',
        number: 4,
        title: 'Temporada 4',
        releaseYear: 2026,
        episodes: [episode('third', 1)],
      ),
    ],
  );
  ProgressEntry progress(
    String id, {
    bool completed = true,
    int seconds = 2400,
  }) => ProgressEntry(
    contentId: 'program',
    title: 'Programa',
    thumbnailUrl: '',
    progressPercent: 1,
    episodeId: id,
    completed: completed,
    positionSeconds: seconds,
  );

  test(
    'concluído sugere o próximo pela ordem do catálogo, sem inventar numeração',
    () {
      final next = progress('first').nextEpisode(detail)!;
      expect(next.episodeId, 'second');
      expect(next.episodeNumber, 32);
      expect(next.seasonNumber, 2);
      expect(next.positionSeconds, 0);
      expect(next.isNextEpisode, isTrue);
      expect(next.showProgress, isFalse);
      expect(next.displaySubtitle, 'Próximo episódio · S02 E32');
      expect(progress('second').nextEpisode(detail)!.seasonNumber, 4);
    },
  );

  test('último, removido e episódio não concluído não geram próximo', () {
    expect(progress('third').nextEpisode(detail), isNull);
    expect(progress('removed').nextEpisode(detail), isNull);
    expect(progress('first', completed: false).nextEpisode(detail), isNull);
  });

  test(
    'barra aparece desde os primeiros segundos, inclusive em vídeos curtos',
    () {
      final early = progress('first', completed: false, seconds: 299);
      expect(early.showProgress, isTrue);
      expect(early.positionSeconds, 299);
      expect(
        progress('first', completed: false, seconds: 2).showProgress,
        isTrue,
      );
      expect(
        progress('first', completed: false, seconds: 0).showProgress,
        isFalse,
      );
      expect(
        progress('first', completed: false, seconds: 300).showProgress,
        isTrue,
      );
    },
  );
}
