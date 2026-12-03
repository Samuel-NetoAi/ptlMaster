class ShortsFeedPage {
  const ShortsFeedPage({
    required this.items,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<ShortVideo> items;
  final bool hasMore;
  final String? nextCursor;

  factory ShortsFeedPage.fromJson(Map<String, dynamic> json) => ShortsFeedPage(
    items: ((json['data'] as List?) ?? const [])
        .map((item) => ShortVideo.fromJson(item as Map<String, dynamic>))
        .toList(),
    hasMore:
        (json['meta'] as Map<String, dynamic>? ?? const {})['has_more']
            as bool? ??
        false,
    nextCursor:
        (json['meta'] as Map<String, dynamic>? ?? const {})['next_cursor']
            as String?,
  );
}

/// Conteúdo "completo" que um short é um recorte de (ex.: short de uma cena
/// de um filme -> o filme) — destino do botão "Play" do rail do Explorar.
/// Nulo na maioria dos shorts hoje (vínculo opcional, definido pelo admin).
class ShortRelatedContent {
  const ShortRelatedContent({
    required this.id,
    required this.title,
    required this.type,
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String type;
  final String? thumbnailUrl;

  factory ShortRelatedContent.fromJson(Map<String, dynamic> json) =>
      ShortRelatedContent(
        id: json['id'] as String,
        title: json['title'] as String,
        type: json['type'] as String,
        thumbnailUrl: json['thumbnail_url'] as String?,
      );
}

class ShortVideo {
  const ShortVideo({
    required this.id,
    required this.videoUrl,
    required this.durationSeconds,
    required this.likesCount,
    required this.viewsCount,
    required this.commentsCount,
    required this.userLiked,
    this.title,
    this.synopsis,
    this.creator,
    this.creatorProfileId,
    this.hashtags = const [],
    this.thumbnailUrl,
    this.relatedContent,
  });

  final String id;
  final String? title;
  final String? synopsis;
  final String? creator;
  final String? creatorProfileId;
  final List<String> hashtags;
  final String videoUrl;
  final String? thumbnailUrl;
  final int durationSeconds;
  final int likesCount;
  final int viewsCount;
  final int commentsCount;
  final bool userLiked;
  final ShortRelatedContent? relatedContent;

  ShortVideo copyWith({
    int? likesCount,
    int? viewsCount,
    int? commentsCount,
    bool? userLiked,
  }) => ShortVideo(
    id: id,
    title: title,
    synopsis: synopsis,
    creator: creator,
    creatorProfileId: creatorProfileId,
    hashtags: hashtags,
    videoUrl: videoUrl,
    thumbnailUrl: thumbnailUrl,
    durationSeconds: durationSeconds,
    likesCount: likesCount ?? this.likesCount,
    viewsCount: viewsCount ?? this.viewsCount,
    commentsCount: commentsCount ?? this.commentsCount,
    userLiked: userLiked ?? this.userLiked,
    relatedContent: relatedContent,
  );

  factory ShortVideo.fromJson(Map<String, dynamic> json) => ShortVideo(
    id: json['id'] as String,
    title: json['title'] as String?,
    synopsis: json['synopsis'] as String?,
    creator: json['creator'] as String?,
    creatorProfileId:
        (json['creator_profile'] as Map<String, dynamic>?)?['id'] as String?,
    hashtags: (json['hashtags'] as List?)?.cast<String>() ?? const [],
    videoUrl: json['video_url'] as String,
    thumbnailUrl: json['thumbnail_url'] as String?,
    // 0 = backend não informou duração → usa a duração real do HLS.
    durationSeconds: (json['duration_seconds'] as int? ?? 0).clamp(0, 3600),
    likesCount: json['likes_count'] as int,
    viewsCount: json['views_count'] as int,
    commentsCount: json['comments_count'] as int? ?? 0,
    userLiked: json['user_liked'] as bool,
    relatedContent: json['related_content'] != null
        ? ShortRelatedContent.fromJson(
            json['related_content'] as Map<String, dynamic>,
          )
        : null,
  );
}
