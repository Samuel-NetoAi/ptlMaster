import 'content_detail.dart';

class ProgressEntry {
  const ProgressEntry({
    required this.contentId,
    required this.title,
    required this.thumbnailUrl,
    required this.progressPercent,
    this.episodeId,
    this.positionSeconds = 0,
    this.completed = false,
    this.seasonNumber,
    this.episodeNumber,
    this.isNextEpisode = false,
    this.durationSeconds,
  });

  final String contentId;
  final String title;
  final String thumbnailUrl;
  final double progressPercent;
  final String? episodeId;
  final int positionSeconds;
  final bool completed;
  final int? seasonNumber;
  final int? episodeNumber;
  final bool isNextEpisode;
  final int? durationSeconds;

  bool get showProgress => !isNextEpisode && positionSeconds > 0;
  String get displaySubtitle =>
      isNextEpisode ? 'Próximo episódio · $episodeLabel' : episodeLabel;

  ProgressEntry? nextEpisode(ContentDetail detail) {
    if (!completed || !detail.isSeriesLike || episodeId == null) return null;
    final next = detail.episodesAfter(episodeId!).firstOrNull;
    if (next == null) return null;
    final seasonIndex = detail.seasons.indexWhere(
      (season) => season.episodes.any((episode) => episode.id == next.id),
    );
    return ProgressEntry(
      contentId: contentId,
      title: title,
      thumbnailUrl: thumbnailUrl,
      progressPercent: 0,
      episodeId: next.id,
      seasonNumber: detail.seasons[seasonIndex].number ?? seasonIndex + 1,
      episodeNumber: next.number,
      isNextEpisode: true,
    );
  }

  String get episodeLabel {
    if (seasonNumber != null && episodeNumber != null) {
      final s = seasonNumber!.toString().padLeft(2, '0');
      final e = episodeNumber!.toString().padLeft(2, '0');
      return 'S$s E$e';
    }
    if (episodeNumber != null) return 'Ep. $episodeNumber';
    return '';
  }

  factory ProgressEntry.fromJson(
    Map<String, dynamic> json, {
    int? measuredDurationSeconds,
  }) {
    final content = json['content'] as Map<String, dynamic>;
    final progress = json['progress'] as Map<String, dynamic>;
    final position = (progress['position_seconds'] as num?)?.toInt() ?? 0;
    final apiDuration = (progress['duration_seconds'] as num?)?.toInt();
    final duration =
        measuredDurationSeconds != null && measuredDurationSeconds > 0
        ? measuredDurationSeconds
        : apiDuration;
    final percent = duration != null && duration > 0
        ? position / duration
        : (progress['percent_complete'] as num? ?? 0) / 100;
    return ProgressEntry(
      contentId: content['id'] as String,
      episodeId: progress['episode_id'] as String?,
      positionSeconds: position,
      durationSeconds: duration,
      completed: progress['completed'] as bool? ?? false,
      title: content['title'] as String,
      thumbnailUrl: content['thumbnail_url'] as String? ?? '',
      progressPercent: percent.clamp(0.0, 1.0),
      seasonNumber: progress['season_number'] as int?,
      episodeNumber: progress['episode_number'] as int?,
    );
  }
}
