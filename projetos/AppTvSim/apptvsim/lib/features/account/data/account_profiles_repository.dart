import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/network/api_client.dart';
import '../../../app/services/active_account_profile.dart';
import '../../../app/services/session_service.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/session_scope.dart';

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.name,
    required this.isPrimary,
    this.avatarUrl,
    this.ownerKey,
  });
  final String? ownerKey;
  final String id;
  final String name;
  final bool isPrimary;
  final String? avatarUrl;
  factory AccountProfile.fromJson(
    Map<String, dynamic> json, {
    String? ownerKey,
  }) => AccountProfile(
    ownerKey: ownerKey,
    id: json['id'] as String,
    name: json['name'] as String,
    isPrimary: json['is_primary'] == true,
    avatarUrl: json['avatar_url'] as String?,
  );
}

class AccountProfilesUnavailable implements Exception {
  const AccountProfilesUnavailable();

  static const message =
      'Perfis adicionais ainda não estão disponíveis. Sua conta continua acessível.';
}

class AccountProfilesRepository {
  AccountProfilesRepository({Dio? dio}) : _client = dio;
  static final instance = AccountProfilesRepository();
  final Dio? _client;
  Dio get _dio => _client ?? ApiClient.instance.dio;
  Future<List<AccountProfile>> list() async {
    final revision = SessionService.instance.revision;
    final owner = await AuthStorage.instance.getAccountId();
    final Response<dynamic> response;
    try {
      response = await _dio.get(
        '/user/profiles',
        options: Options(extra: {'sessionRevision': revision}),
      );
    } on DioException catch (error) {
      if (!SessionService.instance.isCurrent(revision)) {
        throw StateError('Sessão alterada.');
      }
      if (error.response?.statusCode == 404) {
        throw const AccountProfilesUnavailable();
      }
      rethrow;
    }
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    return (response.data['data'] as List)
        .map(
          (raw) => AccountProfile.fromJson(
            Map<String, dynamic>.from(raw as Map),
            ownerKey: owner,
          ),
        )
        .toList();
  }

  Future<AccountProfile> save(String name, {String? id}) async {
    final revision = SessionService.instance.revision;
    final owner = await AuthStorage.instance.getAccountId();
    final response = id == null
        ? await _dio.post(
            '/user/profiles',
            data: {'name': name},
            options: Options(extra: {'sessionRevision': revision}),
          )
        : await _dio.patch(
            '/user/profiles/$id',
            data: {'name': name},
            options: Options(extra: {'sessionRevision': revision}),
          );
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    return AccountProfile.fromJson(
      Map<String, dynamic>.from(response.data['data'] as Map),
      ownerKey: owner,
    );
  }

  Future<void> remove(String id) async {
    final revision = SessionService.instance.revision;
    await _dio.delete(
      '/user/profiles/$id',
      options: Options(extra: {'sessionRevision': revision}),
    );
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
  }

  Future<void> activate(AccountProfile profile) async {
    if (profile.ownerKey != null &&
        profile.ownerKey != await AuthStorage.instance.getAccountId()) {
      throw StateError('Conta alterada.');
    }
    await SessionService.instance.changeProfile(
      () => ActiveAccountProfile.select(profile.id, profile.isPrimary),
    );
  }
}

final accountProfilesProvider = FutureProvider<List<AccountProfile>>((ref) {
  ref.watch(sessionScopeProvider);
  return AccountProfilesRepository.instance.list();
}, retry: (_, _) => null);
