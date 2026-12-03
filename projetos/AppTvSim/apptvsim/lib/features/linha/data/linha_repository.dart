import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import 'models/linha_post.dart';

/// Repositório do feed "Linha" (TV-96/Issue 106).
///
/// Consome `GET /linha/feed` (paginação por cursor) e
/// `POST /linha/{id}/like`, no mesmo formato/contrato de
/// `ShortsRepository` (padrão seguido também no backend — ver
/// `LinhaController`, que espelha `ShortsController`).
class LinhaRepository {
  LinhaRepository._();

  static final instance = LinhaRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<LinhaFeedPage> getFeed({String? cursor, int perPage = 10}) async {
    try {
      final queryParams = <String, dynamic>{'per_page': perPage};
      if (cursor != null) queryParams['cursor'] = cursor;
      final response = await _dio.get(
        '/linha/feed',
        queryParameters: queryParams,
      );
      return LinhaFeedPage.fromJson(response.data as Map<String, dynamic>);
    } catch (error, stackTrace) {
      developer.log(
        'Falha ao carregar feed da Linha.',
        name: 'LinhaRepository',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<({bool liked, int likesCount})> toggleLike(String postId) async {
    final response = await _dio.post('/linha/$postId/like');
    final data = response.data['data'] as Map<String, dynamic>;
    return (
      liked: data['liked'] as bool? ?? false,
      likesCount: data['likes_count'] as int? ?? 0,
    );
  }
}
