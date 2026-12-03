import 'content_detail.dart';

/// Retoma o episódio ou indica o próximo na ordem publicada após concluir.
ContentEpisode? selectPlaybackEpisode(
  ContentDetail content, {
  String? progressEpisodeId,
  bool completed = false,
}) {
  if (!content.isSeriesLike) return null;
  if (completed && progressEpisodeId != null) {
    final next = content.episodesAfter(progressEpisodeId).firstOrNull;
    if (next != null) return next;
  }
  if (!completed && progressEpisodeId != null) {
    final resumed = content.episodeById(progressEpisodeId);
    if (resumed != null) return resumed;
  }
  return content.orderedEpisodes.firstOrNull;
}
