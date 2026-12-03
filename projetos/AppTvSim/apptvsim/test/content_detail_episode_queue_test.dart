import 'package:apptvsim/features/home/data/models/playback_episode_selection.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const firstEpisode = ContentEpisode(
    id: 'ep-1',
    number: 1,
    title: 'Piloto',
    synopsis: 'Primeiro episódio',
    durationMinutes: 42,
    thumbnailUrl: '',
  );
  const secondEpisode = ContentEpisode(
    id: 'ep-2',
    number: 2,
    title: 'Continuação',
    synopsis: 'Segundo episódio',
    durationMinutes: 44,
    thumbnailUrl: '',
  );
  const thirdEpisode = ContentEpisode(
    id: 'ep-3',
    number: 1,
    title: 'Nova temporada',
    synopsis: 'Terceiro episódio',
    durationMinutes: 46,
    thumbnailUrl: '',
  );

  const content = ContentDetail(
    id: 'series-1',
    title: 'Série teste',
    type: 'series',
    heroImageUrl: '',
    thumbnailUrl: '',
    synopsis: 'Sinopse',
    releaseYear: 2026,
    isPremium: false,
    genres: [],
    seasons: [
      ContentSeason(
        id: 'season-1',
        title: 'Temporada 1',
        releaseYear: 2025,
        episodes: [firstEpisode, secondEpisode],
      ),
      ContentSeason(
        id: 'season-2',
        title: 'Temporada 2',
        releaseYear: 2026,
        episodes: [thirdEpisode],
      ),
    ],
  );

  test('play starts first episode or resumes the valid unfinished episode', () {
    expect(selectPlaybackEpisode(content)?.id, 'ep-1');
    expect(
      selectPlaybackEpisode(content, progressEpisodeId: 'ep-2')?.id,
      'ep-2',
    );
    expect(
      selectPlaybackEpisode(content, progressEpisodeId: 'ep-3')?.id,
      'ep-3',
    );
    expect(
      selectPlaybackEpisode(
        content,
        progressEpisodeId: 'ep-2',
        completed: true,
      )?.id,
      'ep-3',
    );
    expect(
      selectPlaybackEpisode(content, progressEpisodeId: 'removed')?.id,
      'ep-1',
    );
  });

  test('returns next episodes across season boundaries', () {
    expect(content.episodesAfter('ep-1').map((episode) => episode.id), [
      'ep-2',
      'ep-3',
    ]);
    expect(content.seasonForEpisode('ep-3')?.title, 'Temporada 2');
  });

  test('returns no next episodes for last or unknown episode', () {
    expect(content.episodesAfter('ep-3'), isEmpty);
    expect(content.episodesAfter('missing'), isEmpty);
  });
}
