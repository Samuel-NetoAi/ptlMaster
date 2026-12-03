import 'community_member.dart';

class RepostSummary {
  const RepostSummary({
    required this.id,
    required this.title,
    this.thumbnailUrl,
    this.type,
  });

  final String id;
  final String title;
  final String? thumbnailUrl;
  final String? type;

  factory RepostSummary.fromJson(Map<String, dynamic> json) => RepostSummary(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    thumbnailUrl: json['thumbnail_url'] as String?,
    type: json['type'] as String?,
  );
}

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.communityId,
    required this.user,
    this.body,
    this.mediaUrl,
    this.mediaType,
    this.repostOf,
    this.viewsCount = 0,
    this.createdAt,
  });

  final String id;
  final String communityId;
  final PublicUserSummary user;
  final String? body;
  final String? mediaUrl;
  final String? mediaType; // 'image' | 'video'
  final RepostSummary? repostOf;
  final int viewsCount;
  final DateTime? createdAt;

  CommunityPost copyWith({int? viewsCount}) => CommunityPost(
    id: id,
    communityId: communityId,
    user: user,
    body: body,
    mediaUrl: mediaUrl,
    mediaType: mediaType,
    repostOf: repostOf,
    viewsCount: viewsCount ?? this.viewsCount,
    createdAt: createdAt,
  );

  factory CommunityPost.fromJson(Map<String, dynamic> json) => CommunityPost(
    id: json['id'] as String,
    communityId: json['community_id'] as String,
    user: PublicUserSummary.fromJson(json['user'] as Map<String, dynamic>),
    body: json['body'] as String?,
    mediaUrl: json['media_url'] as String?,
    mediaType: json['media_type'] as String?,
    repostOf: json['repost_of'] != null
        ? RepostSummary.fromJson(json['repost_of'] as Map<String, dynamic>)
        : null,
    viewsCount: json['views_count'] as int? ?? 0,
    createdAt: json['created_at'] != null
        ? DateTime.tryParse(json['created_at'] as String)
        : null,
  );
}

class CommunityPostsPage {
  const CommunityPostsPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<CommunityPost> items;
  final bool hasMore;
  final String? nextCursor;

  factory CommunityPostsPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return CommunityPostsPage(
      items: ((json['data'] as List?) ?? const [])
          .map((item) => CommunityPost.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: meta['has_more'] as bool? ?? false,
      nextCursor: meta['next_cursor'] as String?,
    );
  }
}

class CommunityTrendingPost {
  const CommunityTrendingPost({required this.post, required this.score});

  final CommunityPost post;
  final double score;

  factory CommunityTrendingPost.fromJson(Map<String, dynamic> json) =>
      CommunityTrendingPost(
        post: CommunityPost.fromJson(json['post'] as Map<String, dynamic>),
        score: (json['score'] as num).toDouble(),
      );
}
