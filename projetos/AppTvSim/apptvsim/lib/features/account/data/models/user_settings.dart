class UserSettings {
  const UserSettings({
    required this.id,
    required this.name,
    required this.email,
    required this.subscriptionStatus,
    required this.preferredLanguage,
    required this.defaultQuality,
    required this.autoplayEnabled,
    this.avatarUrl,
    this.isAdmin = false,
    this.adminRole,
    this.profileId,
    this.profileIsPrimary = true,
  });

  final String? profileId;
  final bool profileIsPrimary;
  final String id;
  final String name;
  final String email;
  final String? avatarUrl;
  final String subscriptionStatus;
  final String preferredLanguage;
  final String defaultQuality;
  final bool autoplayEnabled;
  final bool isAdmin;
  final String? adminRole;

  factory UserSettings.fromJson(Map<String, dynamic> json) => UserSettings(
    profileId: json['profile_id'] as String?,
    profileIsPrimary: json['profile_is_primary'] as bool? ?? true,
    id: json['id'] as String,
    name: json['name'] as String,
    email: json['email'] as String,
    avatarUrl: json['avatar_url'] as String?,
    subscriptionStatus: json['subscription_status'] as String,
    isAdmin: json['is_admin'] as bool? ?? false,
    adminRole: json['admin_role'] as String?,
    preferredLanguage: (json['preferred_language'] as String?) ?? 'pt-BR',
    defaultQuality: (json['default_quality'] as String?) ?? 'auto',
    autoplayEnabled: (json['autoplay_enabled'] as bool?) ?? true,
  );

  UserSettings copyWith({
    String? name,
    String? email,
    String? avatarUrl,
    String? preferredLanguage,
    String? defaultQuality,
    bool? autoplayEnabled,
  }) {
    return UserSettings(
      id: id,
      profileId: profileId,
      profileIsPrimary: profileIsPrimary,
      name: name ?? this.name,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      subscriptionStatus: subscriptionStatus,
      isAdmin: isAdmin,
      adminRole: adminRole,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      autoplayEnabled: autoplayEnabled ?? this.autoplayEnabled,
    );
  }
}
