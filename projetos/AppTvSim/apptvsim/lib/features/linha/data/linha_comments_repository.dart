import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import 'models/linha_comment.dart';

class LinhaCommentsRepository {
  LinhaCommentsRepository._();

  static final instance = LinhaCommentsRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<List<LinhaComment>> fetchComments(String postId) async {
    final response = await _dio.get('/linha/$postId/comments');
    final items = (response.data['data'] as List? ?? const []);
    return items
        .map((item) => LinhaComment.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<LinhaComment> createComment({
    required String postId,
    required String body,
    String? parentCommentId,
  }) async {
    final response = await _dio.post(
      '/linha/$postId/comments',
      data: {'body': body, 'parent_comment_id': parentCommentId},
    );
    return LinhaComment.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  Future<({bool liked, int likesCount})> toggleLike(String commentId) async {
    final response = await _dio.post('/linha/comments/$commentId/like');
    final data = response.data['data'] as Map<String, dynamic>;
    return (
      liked: data['liked'] as bool? ?? false,
      likesCount: data['likes_count'] as int? ?? 0,
    );
  }

  Future<void> deleteComment(String commentId) async {
    await _dio.delete('/linha/comments/$commentId');
  }

  Future<void> reportComment({
    required String commentId,
    required String reason,
  }) async {
    await _dio.post(
      '/linha/comments/$commentId/report',
      data: {'reason': reason},
    );
  }
}
