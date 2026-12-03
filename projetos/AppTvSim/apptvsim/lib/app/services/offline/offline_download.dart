import 'dart:convert';

/// Estado de um download offline. `completed` só é atribuído depois que todos
/// os segmentos existem no disco e a playlist local foi escrita.
enum OfflineDownloadState { queued, downloading, completed, failed }

/// Registro local de um episódio (ou filme) baixado. Guarda os metadados
/// necessários para listar e reproduzir sem rede.
class OfflineDownload {
  const OfflineDownload({
    required this.contentId,
    required this.contentTitle,
    required this.contentType,
    required this.posterUrl,
    required this.quality,
    required this.state,
    required this.createdAt,
    this.episodeId,
    this.episodeTitle,
    this.episodeNumber,
    this.seasonId,
    this.seasonNumber,
    this.seasonTitle,
    this.durationMinutes,
    this.totalSegments = 0,
    this.completedSegments = 0,
    this.bytes = 0,
  });

  final String contentId;
  final String contentTitle;
  final String contentType;
  final String posterUrl;
  final String? episodeId;
  final String? episodeTitle;
  final int? episodeNumber;
  final String? seasonId;
  final int? seasonNumber;
  final String? seasonTitle;
  final int? durationMinutes;
  final String quality;
  final OfflineDownloadState state;
  final DateTime createdAt;
  final int totalSegments;
  final int completedSegments;
  final int bytes;

  /// Identificador estável do item: conteúdo + episódio (ou "movie").
  String get id => keyFor(contentId, episodeId);

  static String keyFor(String contentId, String? episodeId) =>
      '$contentId:${episodeId ?? 'movie'}';

  bool get isCompleted => state == OfflineDownloadState.completed;
  bool get isActive =>
      state == OfflineDownloadState.queued ||
      state == OfflineDownloadState.downloading;

  double get progress => totalSegments == 0
      ? 0
      : (completedSegments / totalSegments).clamp(0, 1).toDouble();

  OfflineDownload copyWith({
    OfflineDownloadState? state,
    int? totalSegments,
    int? completedSegments,
    int? bytes,
    String? quality,
  }) => OfflineDownload(
    contentId: contentId,
    contentTitle: contentTitle,
    contentType: contentType,
    posterUrl: posterUrl,
    episodeId: episodeId,
    episodeTitle: episodeTitle,
    episodeNumber: episodeNumber,
    seasonId: seasonId,
    seasonNumber: seasonNumber,
    seasonTitle: seasonTitle,
    durationMinutes: durationMinutes,
    quality: quality ?? this.quality,
    state: state ?? this.state,
    createdAt: createdAt,
    totalSegments: totalSegments ?? this.totalSegments,
    completedSegments: completedSegments ?? this.completedSegments,
    bytes: bytes ?? this.bytes,
  );

  Map<String, dynamic> toJson() => {
    'content_id': contentId,
    'content_title': contentTitle,
    'content_type': contentType,
    'poster_url': posterUrl,
    'episode_id': episodeId,
    'episode_title': episodeTitle,
    'episode_number': episodeNumber,
    'season_id': seasonId,
    'season_number': seasonNumber,
    'season_title': seasonTitle,
    'duration_minutes': durationMinutes,
    'quality': quality,
    'state': state.name,
    'created_at': createdAt.toUtc().toIso8601String(),
    'total_segments': totalSegments,
    'completed_segments': completedSegments,
    'bytes': bytes,
  };

  String encode() => jsonEncode(toJson());

  /// Registros corrompidos retornam null e são descartados pelo chamador.
  static OfflineDownload? tryDecode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final state = OfflineDownloadState.values
          .where((value) => value.name == json['state'])
          .firstOrNull;
      final contentId = json['content_id'];
      if (state == null || contentId is! String || contentId.isEmpty) {
        return null;
      }
      return OfflineDownload(
        contentId: contentId,
        contentTitle: json['content_title'] as String? ?? '',
        contentType: json['content_type'] as String? ?? 'series',
        posterUrl: json['poster_url'] as String? ?? '',
        episodeId: json['episode_id'] as String?,
        episodeTitle: json['episode_title'] as String?,
        episodeNumber: json['episode_number'] as int?,
        seasonId: json['season_id'] as String?,
        seasonNumber: json['season_number'] as int?,
        seasonTitle: json['season_title'] as String?,
        durationMinutes: json['duration_minutes'] as int?,
        quality: json['quality'] as String? ?? '720p',
        state: state,
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        totalSegments: json['total_segments'] as int? ?? 0,
        completedSegments: json['completed_segments'] as int? ?? 0,
        bytes: json['bytes'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}
