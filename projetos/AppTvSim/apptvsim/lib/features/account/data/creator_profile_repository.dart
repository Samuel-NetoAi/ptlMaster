import '../../../app/network/api_client.dart';

class CreatorProfile {
  const CreatorProfile({
    required this.id,
    required this.name,
    this.avatarUrl,
    required this.followers,
    required this.shortsCount,
    required this.isSelf,
    required this.isFollowing,
  });
  final String id;
  final String name;
  final String? avatarUrl;
  final int followers;
  final int shortsCount;
  final bool isSelf;
  final bool isFollowing;

  factory CreatorProfile.fromJson(Map<String, dynamic> json) => CreatorProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    avatarUrl: json['avatar_url'] as String?,
    followers: (json['followers_count'] as num).toInt(),
    shortsCount: (json['shorts_count'] as num).toInt(),
    isSelf: json['is_self'] as bool,
    isFollowing: json['is_following'] as bool,
  );
}

class CreatorShort {
  const CreatorShort({
    required this.id,
    required this.title,
    required this.thumbnail,
  });
  final String id;
  final String title;
  final String thumbnail;
  factory CreatorShort.fromJson(Map<String, dynamic> json) => CreatorShort(
    id: json['id'] as String,
    title: json['title'] as String,
    thumbnail: json['thumbnail_url'] as String? ?? '',
  );
}

class CreatorShortsPage {
  const CreatorShortsPage(this.items, this.nextCursor);
  final List<CreatorShort> items;
  final String? nextCursor;
}

class CreatorProfileRepository {
  const CreatorProfileRepository();
  Future<CreatorProfile> getProfile(String id) async {
    final response = await ApiClient.instance.dio.get('/creators/$id');
    return CreatorProfile.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<CreatorShortsPage> getShorts(String id, {String? cursor}) async {
    final response = await ApiClient.instance.dio.get(
      '/creators/$id/shorts',
      queryParameters: {'cursor': ?cursor},
    );
    return CreatorShortsPage(
      (response.data['data'] as List)
          .map((item) => CreatorShort.fromJson(item as Map<String, dynamic>))
          .toList(),
      response.data['meta']['next_cursor'] as String?,
    );
  }

  Future<CreatorProfile> setFollowing(String id, bool follow) async {
    final response = follow
        ? await ApiClient.instance.dio.post('/creators/$id/follow')
        : await ApiClient.instance.dio.delete('/creators/$id/follow');
    return CreatorProfile.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }
}
