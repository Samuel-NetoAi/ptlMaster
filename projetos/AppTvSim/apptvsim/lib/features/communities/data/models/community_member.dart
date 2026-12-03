enum CommunityRole {
  admin,
  member;

  static CommunityRole fromJson(String? value) =>
      value == 'admin' ? CommunityRole.admin : CommunityRole.member;
}

enum CommunityMemberStatus {
  active,
  invited,
  requested;

  static CommunityMemberStatus fromJson(String? value) {
    switch (value) {
      case 'invited':
        return CommunityMemberStatus.invited;
      case 'requested':
        return CommunityMemberStatus.requested;
      default:
        return CommunityMemberStatus.active;
    }
  }
}

class PublicUserSummary {
  const PublicUserSummary({
    required this.id,
    required this.name,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String? avatarUrl;

  factory PublicUserSummary.fromJson(Map<String, dynamic> json) =>
      PublicUserSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        avatarUrl: json['avatar_url'] as String?,
      );
}

/// Relação do usuário autenticado com uma comunidade — retorno de
/// `POST /communities/{id}/join`.
class CommunityMembership {
  const CommunityMembership({
    required this.communityId,
    required this.role,
    required this.status,
    this.joinedAt,
  });

  final String communityId;
  final CommunityRole role;
  final CommunityMemberStatus status;
  final DateTime? joinedAt;

  factory CommunityMembership.fromJson(Map<String, dynamic> json) =>
      CommunityMembership(
        communityId: json['community_id'] as String,
        role: CommunityRole.fromJson(json['role'] as String?),
        status: CommunityMemberStatus.fromJson(json['status'] as String?),
        joinedAt: json['joined_at'] != null
            ? DateTime.tryParse(json['joined_at'] as String)
            : null,
      );
}

/// Um membro (ou convidado) de uma comunidade — retorno de
/// `POST /communities/{id}/invite`.
class CommunityMember {
  const CommunityMember({
    required this.user,
    required this.role,
    required this.status,
    this.joinedAt,
  });

  final PublicUserSummary user;
  final CommunityRole role;
  final CommunityMemberStatus status;
  final DateTime? joinedAt;

  factory CommunityMember.fromJson(Map<String, dynamic> json) =>
      CommunityMember(
        user: PublicUserSummary.fromJson(json['user'] as Map<String, dynamic>),
        role: CommunityRole.fromJson(json['role'] as String?),
        status: CommunityMemberStatus.fromJson(json['status'] as String?),
        joinedAt: json['joined_at'] != null
            ? DateTime.tryParse(json['joined_at'] as String)
            : null,
      );
}
