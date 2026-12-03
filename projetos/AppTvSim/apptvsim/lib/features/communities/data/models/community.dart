enum CommunityVisibility {
  public,
  private;

  static CommunityVisibility fromJson(String? value) => value == 'private'
      ? CommunityVisibility.private
      : CommunityVisibility.public;

  String toJson() => name;
}

class Community {
  const Community({
    required this.id,
    required this.name,
    required this.visibility,
    this.description,
    this.memberCount = 0,
    this.isAdmin = false,
    this.createdAt,
  });

  final String id;
  final String name;
  final String? description;
  final CommunityVisibility visibility;
  final int memberCount;
  final bool isAdmin;
  final DateTime? createdAt;

  bool get isPrivate => visibility == CommunityVisibility.private;

  factory Community.fromJson(Map<String, dynamic> json) => Community(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String?,
    visibility: CommunityVisibility.fromJson(json['visibility'] as String?),
    memberCount: json['member_count'] as int? ?? 0,
    isAdmin: json['is_admin'] as bool? ?? false,
    createdAt: json['created_at'] != null
        ? DateTime.tryParse(json['created_at'] as String)
        : null,
  );
}

class CommunitiesPage {
  const CommunitiesPage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<Community> items;
  final bool hasMore;
  final String? nextCursor;

  factory CommunitiesPage.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return CommunitiesPage(
      items: ((json['data'] as List?) ?? const [])
          .map((item) => Community.fromJson(item as Map<String, dynamic>))
          .toList(),
      hasMore: meta['has_more'] as bool? ?? false,
      nextCursor: meta['next_cursor'] as String?,
    );
  }
}
