class PlaybackUnavailableException implements Exception {
  const PlaybackUnavailableException();

  String get message => 'Este conteúdo está temporariamente indisponível.';
}

class PlaybackSource {
  const PlaybackSource({
    required this.streamUrl,
    required this.expiresAt,
    this.localFilePath,
  });

  /// Download offline completo: playlist HLS local, sem rede nem expiração.
  PlaybackSource.local(String path)
    : streamUrl = Uri.file(path).toString(),
      expiresAt = DateTime.utc(9999),
      localFilePath = path;

  final String streamUrl;
  final DateTime expiresAt;
  final String? localFilePath;
  bool get isLocal => localFilePath != null;

  factory PlaybackSource.fromJson(Map<String, dynamic> json) => PlaybackSource(
    streamUrl: json['stream_url'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String),
  );
}

class PlaybackProgress {
  const PlaybackProgress({
    required this.positionSeconds,
    required this.completed,
    this.episodeId,
    this.durationSeconds,
    this.percentComplete,
  });

  final int positionSeconds;
  final bool completed;
  final String? episodeId;
  final int? durationSeconds;
  final int? percentComplete;

  /// Repassa dez segundos de contexto ao retomar, sem alterar o progresso lido.
  int get resumePositionSeconds =>
      completed || positionSeconds <= 10 ? 0 : positionSeconds - 10;

  const PlaybackProgress.empty()
    : positionSeconds = 0,
      completed = false,
      episodeId = null,
      durationSeconds = null,
      percentComplete = null;

  factory PlaybackProgress.fromJson(Map<String, dynamic> json) {
    final progress = json['progress'] as Map<String, dynamic>? ?? json;
    return PlaybackProgress(
      positionSeconds: progress['position_seconds'] as int? ?? 0,
      completed: progress['completed'] as bool? ?? false,
      episodeId: progress['episode_id'] as String?,
      durationSeconds: progress['duration_seconds'] as int?,
      percentComplete: progress['percent_complete'] as int?,
    );
  }
}
