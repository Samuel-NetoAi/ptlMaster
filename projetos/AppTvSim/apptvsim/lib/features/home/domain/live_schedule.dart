enum LiveScheduleBlockType { content, commercial }

class LiveScheduleFormatException implements Exception {
  const LiveScheduleFormatException(this.message);

  final String message;

  @override
  String toString() => 'LiveScheduleFormatException: $message';
}

class LiveSchedule {
  LiveSchedule(Iterable<LiveScheduleBlock> blocks)
    : blocks = List.unmodifiable(
        blocks.toList()..sort((first, second) {
          final day = first.dayOfWeek.compareTo(second.dayOfWeek);
          return day != 0
              ? day
              : first.startSeconds.compareTo(second.startSeconds);
        }),
      );

  factory LiveSchedule.fromJson(Object? value) {
    if (value is! List) {
      throw const LiveScheduleFormatException(
        'A resposta da grade precisa conter uma lista em data.',
      );
    }
    return LiveSchedule(
      value.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const LiveScheduleFormatException(
            'A grade contém um bloco inválido.',
          );
        }
        return LiveScheduleBlock.fromJson(item);
      }),
    );
  }

  static final empty = LiveSchedule(const []);

  final List<LiveScheduleBlock> blocks;

  bool get isEmpty => blocks.isEmpty;

  List<LiveScheduleBlock> forDay(int dayOfWeek) =>
      List.unmodifiable(blocks.where((block) => block.dayOfWeek == dayOfWeek));

  LiveScheduleBlock? currentAt(DateTime now) {
    final day = carbonDayOfWeek(now);
    final second = now.hour * 3600 + now.minute * 60 + now.second;
    for (final block in blocks) {
      if (block.dayOfWeek == day && block.containsSecond(second)) return block;
    }
    return null;
  }

  LiveScheduleBlock? nextAfter(DateTime now) {
    if (blocks.isEmpty) return null;
    final day = carbonDayOfWeek(now);
    final second = now.hour * 3600 + now.minute * 60 + now.second;
    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final candidateDay = (day + dayOffset) % 7;
      for (final block in forDay(candidateDay)) {
        if (dayOffset > 0 || block.startSeconds > second) return block;
      }
    }
    return blocks.first;
  }

  static int carbonDayOfWeek(DateTime date) => date.weekday % 7;
}

class LiveScheduleBlock {
  const LiveScheduleBlock({
    required this.id,
    required this.type,
    required this.dayOfWeek,
    required this.startSeconds,
    required this.endSeconds,
    this.content,
    this.episode,
  });

  factory LiveScheduleBlock.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final rawType = json['type'];
    final day = json['day_of_week'];
    final rawContent = json['content'];
    final rawEpisode = json['episode'];

    if (id is! String || id.trim().isEmpty) {
      throw const LiveScheduleFormatException(
        'Um bloco da grade está sem identificador.',
      );
    }
    final type = switch (rawType) {
      'conteudo' => LiveScheduleBlockType.content,
      'comercial' => LiveScheduleBlockType.commercial,
      _ => throw LiveScheduleFormatException(
        'Tipo de bloco desconhecido: $rawType.',
      ),
    };
    if (day is! int || day < 0 || day > 6) {
      throw LiveScheduleFormatException('Dia da semana inválido no bloco $id.');
    }

    final start = _parseTimeInSeconds(json['start_time'], allow24: false);
    final end = _parseTimeInSeconds(json['end_time'], allow24: true);
    if (end <= start) {
      throw LiveScheduleFormatException(
        'O bloco $id precisa terminar depois de começar.',
      );
    }

    final content = rawContent is Map<String, dynamic>
        ? LiveScheduleContent.fromJson(rawContent)
        : null;
    final episode = rawEpisode is Map<String, dynamic>
        ? LiveScheduleEpisode.fromJson(rawEpisode)
        : null;
    if (type == LiveScheduleBlockType.content &&
        ((content == null) == (episode == null))) {
      throw LiveScheduleFormatException(
        'O bloco $id precisa referenciar conteúdo ou episódio.',
      );
    }
    if (type == LiveScheduleBlockType.commercial &&
        (content != null || episode != null)) {
      throw LiveScheduleFormatException(
        'O intervalo comercial $id não pode referenciar conteúdo.',
      );
    }

    return LiveScheduleBlock(
      id: id,
      type: type,
      dayOfWeek: day,
      startSeconds: start,
      endSeconds: end,
      content: content,
      episode: episode,
    );
  }

  final String id;
  final LiveScheduleBlockType type;
  final int dayOfWeek;
  final int startSeconds;
  final int endSeconds;
  final LiveScheduleContent? content;
  final LiveScheduleEpisode? episode;

  bool get isCommercial => type == LiveScheduleBlockType.commercial;

  String get title {
    if (isCommercial) return 'Intervalo comercial';
    if (content != null) return content!.title;
    return episode!.displayTitle;
  }

  String? get subtitle {
    final value = episode?.title.trim();
    if (value == null || value.isEmpty || value == title) return null;
    return value;
  }

  String? get thumbnailUrl => content?.thumbnailUrl ?? episode?.thumbnailUrl;

  String? get playbackContentId => content?.id ?? episode?.contentId;

  String? get playbackEpisodeId => episode?.id;

  bool get isPlayable => playbackContentId != null;

  String get startLabel => _formatSeconds(startSeconds);

  String get endLabel => _formatSeconds(endSeconds);

  String get timeRange => '$startLabel – $endLabel';

  bool containsSecond(int second) =>
      second >= startSeconds && second < endSeconds;

  double progressAt(DateTime now) {
    if (LiveSchedule.carbonDayOfWeek(now) != dayOfWeek) return 0;
    final second = now.hour * 3600 + now.minute * 60 + now.second;
    return ((second - startSeconds) / (endSeconds - startSeconds)).clamp(
      0.0,
      1.0,
    );
  }
}

class LiveScheduleContent {
  const LiveScheduleContent({
    required this.id,
    required this.title,
    required this.type,
    this.thumbnailUrl,
  });

  factory LiveScheduleContent.fromJson(Map<String, dynamic> json) {
    return LiveScheduleContent(
      id: _requiredString(json, 'id'),
      title: _requiredString(json, 'title'),
      type: _requiredString(json, 'type'),
      thumbnailUrl: json['thumbnail_url'] as String?,
    );
  }

  final String id;
  final String title;
  final String type;
  final String? thumbnailUrl;
}

class LiveScheduleEpisode {
  const LiveScheduleEpisode({
    required this.id,
    required this.title,
    required this.number,
    this.thumbnailUrl,
    this.seriesTitle,
    this.seasonNumber,
    this.contentId,
  });

  factory LiveScheduleEpisode.fromJson(Map<String, dynamic> json) {
    final number = json['number'];
    if (number is! int) {
      throw const LiveScheduleFormatException(
        'Um episódio da grade está sem número válido.',
      );
    }
    return LiveScheduleEpisode(
      id: _requiredString(json, 'id'),
      title: _requiredString(json, 'title'),
      number: number,
      thumbnailUrl: json['thumbnail_url'] as String?,
      seriesTitle: json['series_title'] as String?,
      seasonNumber: json['season_number'] as int?,
      // O alias mantém compatibilidade com builds intermediários do backend.
      contentId:
          json['content_id'] as String? ?? json['series_content_id'] as String?,
    );
  }

  final String id;
  final String title;
  final int number;
  final String? thumbnailUrl;
  final String? seriesTitle;
  final int? seasonNumber;
  final String? contentId;

  String get displayTitle {
    final series = seriesTitle?.trim();
    if (series == null || series.isEmpty) return title;
    final season = seasonNumber;
    return season == null ? '$series E$number' : '$series T${season}E$number';
  }
}

int _parseTimeInSeconds(Object? value, {required bool allow24}) {
  if (value is! String) {
    throw const LiveScheduleFormatException('Horário ausente na grade.');
  }
  final match = RegExp(r'^(\d{2}):(\d{2})(?::(\d{2}))?$').firstMatch(value);
  if (match == null) {
    throw LiveScheduleFormatException('Horário inválido: $value.');
  }
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  final second = int.parse(match.group(3) ?? '0');
  if (minute > 59 ||
      second > 59 ||
      hour > 24 ||
      (hour == 24 && (!allow24 || minute != 0 || second != 0))) {
    throw LiveScheduleFormatException('Horário inválido: $value.');
  }
  return hour * 3600 + minute * 60 + second;
}

String _formatSeconds(int seconds) {
  final hour = seconds ~/ 3600;
  final minute = (seconds % 3600) ~/ 60;
  final second = seconds % 60;
  final hourAndMinute =
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  return second == 0
      ? hourAndMinute
      : '$hourAndMinute:${second.toString().padLeft(2, '0')}';
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw LiveScheduleFormatException('Campo obrigatório ausente: $key.');
  }
  return value;
}
