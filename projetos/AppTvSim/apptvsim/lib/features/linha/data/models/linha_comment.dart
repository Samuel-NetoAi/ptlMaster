import 'package:apptvsim/features/comments/social_comment.dart';

class LinhaComment implements SocialComment {
  const LinhaComment({
    required this.id,
    required this.body,
    required this.isDeleted,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    required this.likesCount,
    required this.userLiked,
    required this.repliesCount,
    required this.replies,
    required this.canDelete,
    this.authorAvatarUrl,
    this.parentCommentId,
  });

  @override
  final String id;

  /// Null quando [isDeleted] — comentário apagado vira placeholder
  /// ("[comentário removido]"), mas as respostas continuam preservadas.
  @override
  final String? body;
  @override
  final bool isDeleted;
  final String authorId;
  @override
  final String authorName;
  @override
  final String? authorAvatarUrl;
  final String? parentCommentId;
  @override
  final DateTime createdAt;
  @override
  final int likesCount;
  @override
  final bool userLiked;
  final int repliesCount;
  final List<LinhaComment> replies;
  @override
  final bool canDelete;

  factory LinhaComment.fromJson(Map<String, dynamic> json) {
    final author = (json['author'] as Map<String, dynamic>? ?? const {});
    return LinhaComment(
      id: json['id'] as String,
      body: json['body'] as String?,
      isDeleted: json['is_deleted'] as bool? ?? false,
      authorId: author['id'] as String? ?? '',
      authorName: author['name'] as String? ?? 'Usuário',
      authorAvatarUrl: author['avatar_url'] as String?,
      parentCommentId: json['parent_comment_id'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      likesCount: json['likes_count'] as int? ?? 0,
      userLiked: json['user_liked'] as bool? ?? false,
      repliesCount: json['replies_count'] as int? ?? 0,
      canDelete: json['can_delete'] as bool? ?? false,
      replies: ((json['replies'] as List?) ?? const [])
          .map((item) => LinhaComment.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  LinhaComment copyWith({int? likesCount, bool? userLiked}) {
    return LinhaComment(
      id: id,
      body: body,
      isDeleted: isDeleted,
      authorId: authorId,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      parentCommentId: parentCommentId,
      createdAt: createdAt,
      likesCount: likesCount ?? this.likesCount,
      userLiked: userLiked ?? this.userLiked,
      repliesCount: repliesCount,
      replies: replies,
      canDelete: canDelete,
    );
  }
}
