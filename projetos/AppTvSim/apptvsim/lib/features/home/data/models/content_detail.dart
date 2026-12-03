import 'movie_details_metadata.dart';
import 'temporary_program_artwork.dart';
import 'content_card.dart';
import 'program_title_preview.dart';

class ContentUserProgress {
  const ContentUserProgress({
    this.episodeId,
    required this.positionSeconds,
    required this.completed,
  });

  final String? episodeId;
  final int positionSeconds;
  final bool completed;

  factory ContentUserProgress.fromJson(Map<String, dynamic> json) =>
      ContentUserProgress(
        episodeId: json['episode_id'] as String?,
        positionSeconds: json['position_seconds'] as int? ?? 0,
        completed: json['completed'] as bool? ?? false,
      );
}

class ContentDetail {
  const ContentDetail({
    required this.id,
    required this.title,
    required this.type,
    required this.heroImageUrl,
    required this.thumbnailUrl,
    required this.synopsis,
    required this.releaseYear,
    required this.isPremium,
    required this.genres,
    this.durationMinutes,
    this.rating,
    this.director,
    this.titleArtworkUrl,
    this.cast = const [],
    this.participants = const [],
    this.producers = const [],
    this.productionCompany,
    this.ratingDescriptors = const [],
    this.ratingReason,
    this.seasons = const [],
    this.inWatchlist = false,
    this.userProgress,
    this.movieDetails = const MovieDetailsMetadata(),
  });

  final String id;
  final String title;
  final String type;
  final String heroImageUrl;
  final String thumbnailUrl;
  final String synopsis;
  final int releaseYear;
  final bool isPremium;
  final List<String> genres;
  final int? durationMinutes;
  final String? rating;
  final String? director;
  final String? titleArtworkUrl;
  final List<String> cast;
  final List<String> participants;
  final List<String> producers;
  final String? productionCompany;
  final List<String> ratingDescriptors;
  final String? ratingReason;
  final List<ContentSeason> seasons;
  final bool inWatchlist;
  final ContentUserProgress? userProgress;
  final MovieDetailsMetadata movieDetails;

  bool get isSeriesLike => type == 'series' || type == 'miniseries';

  String get formattedGenres =>
      genres.isEmpty ? 'Conteúdo original' : genres.join(' • ');

  String get formattedDuration {
    if (durationMinutes == null || durationMinutes == 0) {
      return isSeriesLike ? 'Episódios variáveis' : 'Duração não informada';
    }
    final hours = durationMinutes! ~/ 60;
    final minutes = durationMinutes! % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '${hours}h';
    return '${hours}h ${minutes}min';
  }

  String get formattedCast => cast.join(', ');

  String get ctaLabel {
    if (isSeriesLike &&
        seasons.isNotEmpty &&
        seasons.first.episodes.isNotEmpty) {
      return 'Assistir ${seasons.first.episodes.first.label}';
    }
    return 'Assistir agora';
  }

  /// Todos os episódios na ordem em que devem ser assistidos, atravessando
  /// as temporadas na mesma ordem entregue pelo catálogo.
  List<ContentEpisode> get orderedEpisodes => [
    for (final season in seasons) ...season.episodes,
  ];

  ContentEpisode? episodeById(String id) {
    for (final episode in orderedEpisodes) {
      if (episode.id == id) return episode;
    }
    return null;
  }

  ContentSeason? seasonForEpisode(String episodeId) {
    for (final season in seasons) {
      if (season.episodes.any((episode) => episode.id == episodeId)) {
        return season;
      }
    }
    return null;
  }

  List<ContentEpisode> episodesAfter(String episodeId) {
    final episodes = orderedEpisodes;
    final currentIndex = episodes.indexWhere(
      (episode) => episode.id == episodeId,
    );
    if (currentIndex < 0 || currentIndex == episodes.length - 1) {
      return const [];
    }
    return episodes.sublist(currentIndex + 1);
  }

  factory ContentDetail.fromJson(Map<String, dynamic> json) => ContentDetail(
    id: json['id'] as String,
    title: json['title'] as String,
    type: json['type'] as String,
    heroImageUrl: ProgramTitlePreview.hero(
      json['id'] as String,
      TemporaryProgramArtwork.resolve(
        json['id'] as String,
        json['hero_image_url'] as String? ?? '',
      ),
      ProgramTitlePreview.title(
        json['id'] as String,
        json['title_artwork_url'] as String?,
      ),
    ),
    thumbnailUrl: TemporaryProgramArtwork.resolve(
      json['id'] as String,
      json['thumbnail_url'] as String? ?? '',
    ),
    synopsis: json['synopsis'] as String,
    releaseYear: json['release_year'] as int,
    isPremium: json['is_premium'] as bool,
    genres: (json['genres'] as List?)?.cast<String>() ?? const [],
    durationMinutes: json['duration_minutes'] as int?,
    rating: json['rating'] as String?,
    director: json['director'] as String?,
    titleArtworkUrl: ProgramTitlePreview.title(
      json['id'] as String,
      json['title_artwork_url'] as String?,
    ),
    cast: (json['cast'] as List?)?.cast<String>() ?? const [],
    participants: (json['participants'] as List?)?.cast<String>() ?? const [],
    producers: (json['producers'] as List?)?.cast<String>() ?? const [],
    productionCompany: json['production_company'] as String?,
    ratingDescriptors:
        (json['rating_descriptors'] as List?)?.cast<String>() ?? const [],
    ratingReason: json['rating_reason'] as String?,
    seasons: ((json['seasons'] as List?) ?? const [])
        .map(
          (item) => ContentSeason.fromJson(
            item as Map<String, dynamic>,
            fallbackArtwork: TemporaryProgramArtwork.resolve(
              json['id'] as String,
              json['thumbnail_url'] as String? ?? '',
            ),
          ),
        )
        .toList(),
    movieDetails: json['movie_details'] is Map<String, dynamic>
        ? MovieDetailsMetadata.fromJson(
            json['movie_details'] as Map<String, dynamic>,
          )
        : const MovieDetailsMetadata(),
    inWatchlist: json['in_watchlist'] as bool? ?? false,
    userProgress: json['user_progress'] == null
        ? null
        : ContentUserProgress.fromJson(
            json['user_progress'] as Map<String, dynamic>,
          ),
  );

  ContentCard toCard() {
    return ContentCard(
      id: id,
      title: title,
      type: type,
      thumbnailUrl: thumbnailUrl,
      releaseYear: releaseYear,
      isPremium: isPremium,
      durationMinutes: durationMinutes,
      rating: rating,
      director: director,
      titleArtworkUrl: titleArtworkUrl,
      genres: genres,
    );
  }
}

class ContentSeason {
  const ContentSeason({
    required this.id,
    required this.title,
    required this.releaseYear,
    required this.episodes,
    this.number,
  });

  final String id;
  final String title;
  final int releaseYear;
  final List<ContentEpisode> episodes;
  final int? number;

  factory ContentSeason.fromJson(
    Map<String, dynamic> json, {
    String fallbackArtwork = '',
  }) => ContentSeason(
    id: json['id'] as String,
    number: json['season_number'] as int?,
    title: json['title'] as String,
    releaseYear: json['release_year'] as int,
    episodes: ((json['episodes'] as List?) ?? const [])
        .map(
          (item) => ContentEpisode.fromJson(
            item as Map<String, dynamic>,
            fallbackArtwork: fallbackArtwork,
          ),
        )
        .toList(),
  );
}

class ContentEpisode {
  const ContentEpisode({
    required this.id,
    required this.number,
    required this.title,
    required this.synopsis,
    required this.durationMinutes,
    required this.thumbnailUrl,
  });

  final String id;
  final int number;
  final String title;
  final String synopsis;
  final int durationMinutes;
  final String thumbnailUrl;

  String get label => 'E$number';

  factory ContentEpisode.fromJson(
    Map<String, dynamic> json, {
    String fallbackArtwork = '',
  }) => ContentEpisode(
    id: json['id'] as String,
    number: json['number'] as int,
    title: json['title'] as String,
    synopsis: json['synopsis'] as String,
    durationMinutes: json['duration_minutes'] as int,
    thumbnailUrl: TemporaryProgramArtwork.resolve(
      json['id'] as String,
      (json['thumbnail_url'] as String?)?.trim().isNotEmpty == true
          ? json['thumbnail_url'] as String
          : fallbackArtwork,
    ),
  );
}
