import 'dart:io';

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/active_account_profile.dart';
import '../../auth/data/auth_repository.dart';
import '../../../app/services/saved_accounts.dart';
import '../../../app/services/session_service.dart';
import 'models/user_settings.dart';

class UserSettingsRepository {
  UserSettingsRepository._();
  static final instance = UserSettingsRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<UserSettings> getProfile() async {
    final revision = SessionService.instance.revision;
    final response = await _dio.get(
      '/user/profile',
      options: Options(extra: {'sessionRevision': revision}),
    );
    _requireCurrentSession(revision);
    final profile = UserSettings.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
    if (profile.profileId != null && await ActiveAccountProfile.id() == null) {
      await ActiveAccountProfile.select(
        profile.profileId!,
        profile.profileIsPrimary,
        expectedRevision: revision,
      );
      _requireCurrentSession(revision);
    }
    _requireCurrentSession(revision);
    await AuthStorage.instance.saveAdminAccess(
      isAdmin: profile.isAdmin,
      adminRole: profile.adminRole,
    );
    _requireCurrentSession(revision);
    return profile;
  }

  Future<UserSettings> updateProfile({
    required String name,
    required String email,
    required String preferredLanguage,
    required String defaultQuality,
    required bool autoplayEnabled,
    String? avatarUrl,
  }) async {
    final revision = SessionService.instance.revision;
    final active = await ActiveAccountProfile.id();
    if (active != null) {
      await _dio.patch(
        '/user/profiles/$active',
        options: Options(extra: {'sessionRevision': revision}),
        data: {
          'name': name,
          'preferred_language': preferredLanguage,
          'default_quality': defaultQuality,
          'autoplay_enabled': autoplayEnabled,
        },
      );
      _requireCurrentSession(revision);
      if (email != await AuthStorage.instance.getAccountEmail()) {
        await _dio.put(
          '/user/profile',
          data: {'email': email},
          options: Options(extra: {'sessionRevision': revision}),
        );
      }
      _requireCurrentSession(revision);
      return getProfile();
    }
    final response = await _dio.put(
      '/user/profile',
      options: Options(extra: {'sessionRevision': revision}),
      data: {
        'name': name,
        'email': email,
        'preferred_language': preferredLanguage,
        'default_quality': defaultQuality,
        'autoplay_enabled': autoplayEnabled,
        'avatar_url': avatarUrl,
      },
    );
    _requireCurrentSession(revision);
    final profile = UserSettings.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
    _requireCurrentSession(revision);
    await AuthStorage.instance.saveAdminAccess(
      isAdmin: profile.isAdmin,
      adminRole: profile.adminRole,
    );
    _requireCurrentSession(revision);
    return profile;
  }

  Future<String> updateAvatar(File avatarFile) async {
    final revision = SessionService.instance.revision;
    final fileName = avatarFile.uri.pathSegments.last;
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(
        avatarFile.path,
        filename: fileName,
      ),
    });
    try {
      final active = await ActiveAccountProfile.id();
      final response = await _dio.post(
        active == null ? '/user/avatar' : '/user/profiles/$active/avatar',
        data: formData,
        options: Options(extra: {'sessionRevision': revision}),
      );
      _requireCurrentSession(revision);
      return response.data['data']['avatar_url'] as String;
    } on DioException catch (e) {
      throw AuthException(_extractMessage(e));
    }
  }

  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _dio.put(
        '/user/password',
        data: {
          'current_password': currentPassword,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );
    } on DioException catch (e) {
      throw AuthException(_extractMessage(e));
    }
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    final revision = SessionService.instance.revision;
    try {
      await _dio.delete(
        '/user/account',
        data: {'current_password': currentPassword},
      );
      if (SessionService.instance.isCurrent(revision)) {
        await SessionService.instance.endSession(deleteAccountData: true);
      }
    } on DioException catch (e) {
      throw AuthException(_extractMessage(e));
    }
  }

  /// Sair encerra a conta ativa e a tira da lista deste aparelho; as outras
  /// contas guardadas continuam disponíveis na tela de login.
  Future<void> logout() async {
    final revision = SessionService.instance.revision;
    final accountKey = await SavedAccounts.currentKey();
    try {
      await _dio.post(
        '/auth/logout',
        options: Options(extra: {'skipRefresh': true}),
      );
    } catch (_) {
      // Local logout still must complete even if the server call fails.
    } finally {
      if (SessionService.instance.isCurrent(revision)) {
        await SessionService.instance.endSession();
      }
      if (accountKey != null) {
        try {
          await SavedAccounts.instance.forget(accountKey);
        } catch (_) {}
      }
    }
  }

  void _requireCurrentSession(int revision) {
    if (!SessionService.instance.isCurrent(revision)) {
      throw const AuthException('Sessão encerrada.');
    }
  }

  String _extractMessage(DioException e) {
    try {
      final body = e.response?.data as Map<String, dynamic>?;
      final message = body?['error']?['message'] as String?;
      if (message != null && message.isNotEmpty) return message;
    } catch (_) {}
    return 'Não foi possível salvar as alterações.';
  }
}
