import 'temporary_program_artwork.dart';
import 'program_title_preview.dart';

class ContentCard {
  const ContentCard({
    required this.id,
    required this.title,
    required this.type,
    required this.thumbnailUrl,
    required this.releaseYear,
    required this.isPremium,
    this.bannerUrl,
    this.titleArtworkUrl,
    this.durationMinutes,
    this.rating,
    this.director,
    this.genres = const [],
    this.previewUrl,
    this.supportsNavigation = true,
    this.publishedAt,
  });

  final String id;
  final String title;
  final String type; // 'movie' | 'series'
  final String thumbnailUrl;
  final String? bannerUrl;
  final String? titleArtworkUrl;

  String get heroArtworkUrl =>
      ProgramTitlePreview.hero(id, landscapeUrl, titleArtworkUrl);

  bool get titleEmbeddedInImage =>
      titleArtworkUrl?.trim().isNotEmpty != true &&
      TemporaryProgramArtwork.hasEmbeddedTitle(id, thumbnailUrl);

  String get landscapeUrl =>
      bannerUrl?.trim().isNotEmpty == true ? bannerUrl! : thumbnailUrl;
  final int releaseYear;
  final bool isPremium;
  final int? durationMinutes;
  final String? rating;
  final String? director;
  final List<String> genres;
  final String? previewUrl;
  final bool supportsNavigation;

  /// Primeira publicação no catálogo (`published_at` da API). Nulo em APIs
  /// que ainda não mandam o campo.
  final DateTime? publishedAt;

  bool get isSeriesLike => type == 'series' || type == 'miniseries';
  bool get isSingleTitle => type == 'movie' || type == 'doc' || type == 'short';

  String get typeLabel => switch (type) {
    'movie' => 'Filmes',
    'series' => 'Séries',
    'miniseries' => 'Minisséries',
    'doc' => 'Documentários',
    'short' => 'Shorts',
    _ => 'Outros',
  };

  factory ContentCard.fromJson(Map<String, dynamic> json) => ContentCard(
    id: json['id'] as String,
    title: json['title'] as String,
    type: json['type'] as String,
    thumbnailUrl: TemporaryProgramArtwork.resolve(
      json['id'] as String,
      json['thumbnail_url'] as String? ?? '',
    ),
    bannerUrl: TemporaryProgramArtwork.resolve(
      json['id'] as String,
      json['banner_url'] as String? ?? json['thumbnail_url'] as String? ?? '',
    ),
    releaseYear: json['release_year'] as int,
    isPremium: json['is_premium'] as bool,
    durationMinutes: json['duration_minutes'] as int?,
    rating: json['rating'] as String?,
    director: json['director'] as String?,
    titleArtworkUrl: ProgramTitlePreview.title(
      json['id'] as String,
      json['title_artwork_url'] as String?,
    ),
    genres: (json['genres'] as List?)?.cast<String>() ?? [],
    previewUrl: json['preview_url'] as String?,
    publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
  );
}
