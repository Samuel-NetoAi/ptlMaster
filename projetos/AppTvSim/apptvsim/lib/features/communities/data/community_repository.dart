import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import 'models/community.dart';
import 'models/community_member.dart';
import 'models/community_post.dart';

/// Comunidades (Issue 107) — pesquisar, criar, participar, convidar
/// membros, e a "Linha"/"Tendências" privadas de cada comunidade.
/// Endpoints reais do Filipe, já implementados no backend.
class CommunityRepository {
  CommunityRepository._();

  static final instance = CommunityRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<CommunitiesPage> search({
    String? query,
    String? cursor,
    int perPage = 20,
  }) async {
    final queryParams = <String, dynamic>{'per_page': perPage};
    if (query != null && query.trim().isNotEmpty) {
      queryParams['q'] = query.trim();
    }
    if (cursor != null) queryParams['cursor'] = cursor;

    final response = await _dio.get(
      '/communities',
      queryParameters: queryParams,
    );
    return CommunitiesPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<Community> create({
    required String name,
    String? description,
    CommunityVisibility visibility = CommunityVisibility.public,
  }) async {
    try {
      final response = await _dio.post(
        '/communities',
        data: {
          'name': name,
          'description': description,
          'visibility': visibility.toJson(),
        },
      );
      return Community.fromJson(response.data['data'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw AuthException(
        _extractMessage(e, fallback: 'Não foi possível criar a comunidade.'),
      );
    }
  }

  Future<Community> show(String communityId) async {
    final response = await _dio.get('/communities/$communityId');
    return Community.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  Future<Community> update(
    String communityId, {
    String? name,
    String? description,
    CommunityVisibility? visibility,
  }) async {
    try {
      final response = await _dio.put(
        '/communities/$communityId',
        data: {
          'name': ?name,
          'description': ?description,
          if (visibility != null) 'visibility': visibility.toJson(),
        },
      );
      return Community.fromJson(response.data['data'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw AuthException(
        _extractMessage(e, fallback: 'Não foi possível salvar a comunidade.'),
      );
    }
  }

  Future<CommunityMembership> join(String communityId) async {
    try {
      final response = await _dio.post('/communities/$communityId/join');
      return CommunityMembership.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw AuthException(
        _extractMessage(e, fallback: 'Não foi possível entrar na comunidade.'),
      );
    }
  }

  Future<CommunityMember> invite(
    String communityId, {
    required String email,
  }) async {
    try {
      final response = await _dio.post(
        '/communities/$communityId/invite',
        data: {'email': email},
      );
      return CommunityMember.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw AuthException(
        _extractMessage(e, fallback: 'Não foi possível enviar o convite.'),
      );
    }
  }

  Future<CommunityPostsPage> posts(
    String communityId, {
    String? cursor,
    int perPage = 20,
  }) async {
    final queryParams = <String, dynamic>{'per_page': perPage};
    if (cursor != null) queryParams['cursor'] = cursor;

    final response = await _dio.get(
      '/communities/$communityId/posts',
      queryParameters: queryParams,
    );
    return CommunityPostsPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<CommunityPost> createPost(
    String communityId, {
    String? body,
    String? mediaUrl,
    String? mediaType,
  }) async {
    try {
      final response = await _dio.post(
        '/communities/$communityId/posts',
        data: {'body': body, 'media_url': mediaUrl, 'media_type': mediaType},
      );
      return CommunityPost.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw AuthException(
        _extractMessage(e, fallback: 'Não foi possível publicar.'),
      );
    }
  }

  Future<List<CommunityTrendingPost>> trending(
    String communityId, {
    int limit = 10,
  }) async {
    final response = await _dio.get(
      '/communities/$communityId/posts/trending',
      queryParameters: {'limit': limit},
    );
    final items = (response.data['data'] as List?) ?? const [];
    return items
        .map(
          (item) =>
              CommunityTrendingPost.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<int> registerPostView(String communityId, String postId) async {
    final response = await _dio.post(
      '/communities/$communityId/posts/$postId/view',
    );
    final data = response.data['data'] as Map<String, dynamic>;
    return data['views_count'] as int? ?? 0;
  }

  String _extractMessage(DioException e, {required String fallback}) {
    try {
      final body = e.response?.data as Map<String, dynamic>?;
      final message = body?['error']?['message'] as String?;
      if (message != null && message.isNotEmpty) return message;
    } catch (_) {}
    return fallback;
  }
}
