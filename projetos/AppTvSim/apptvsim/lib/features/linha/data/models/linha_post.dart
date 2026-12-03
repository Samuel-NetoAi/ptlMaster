/// Post do feed "Linha" (TV-96/Issue 106) — estilo feed do Instagram: autor,
/// legenda opcional e mídia opcional (imagem por enquanto; `mediaType`
/// já suporta 'video' para quando o player entrar nesse feed).
class LinhaPost {
  const LinhaPost({
    required this.id,
    required this.authorName,
    this.authorAvatarUrl,
    this.body,
    this.mediaUrl,
    this.mediaType,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.userLiked = false,
    this.createdAt,
  });

  final String id;
  final String authorName;
  final String? authorAvatarUrl;
  final String? body;
  final String? mediaUrl;
  final String? mediaType; // 'image' | 'video'
  final int likesCount;
  final int commentsCount;
  final bool userLiked;
  final DateTime? createdAt;

  LinhaPost copyWith({int? likesCount, bool? userLiked, int? commentsCount}) {
    return LinhaPost(
      id: id,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      body: body,
      mediaUrl: mediaUrl,
      mediaType: mediaType,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      userLiked: userLiked ?? this.userLiked,
      createdAt: createdAt,
    );
  }

  factory LinhaPost.fromJson(Map<String, dynamic> json) => LinhaPost(
    id: json['id'] as String,
    authorName: json['author_name'] as String,
    authorAvatarUrl: json['author_avatar_url'] as String?,
    body: json['body'] as String?,
    mediaUrl: json['media_url'] as String?,
    mediaType: json['media_type'] as String?,
    likesCount: json['likes_count'] as int? ?? 0,
    commentsCount: json['comments_count'] as int? ?? 0,
    userLiked: json['user_liked'] as bool? ?? false,
    createdAt: json['created_at'] != null
        ? DateTime.tryParse(json['created_at'] as String)
        : null,
  );
}

class LinhaFeedPage {
  const LinhaFeedPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<LinhaPost> items;
  final bool hasMore;
  final String? nextCursor;

  factory LinhaFeedPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return LinhaFeedPage(
      items: ((json['data'] as List?) ?? const [])
          .map((item) => LinhaPost.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: meta['has_more'] as bool? ?? false,
      nextCursor: meta['next_cursor'] as String?,
    );
  }
}

/// Hora relativa ("agora", "2 h", "1 d") usada tanto no card do feed
/// quanto no viewer em tela cheia.
String linhaRelativeTime(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'agora';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  if (diff.inHours < 24) return '${diff.inHours} h';
  return '${diff.inDays} d';
}
