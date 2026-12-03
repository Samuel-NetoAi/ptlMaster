import 'dart:io';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/services/auth_storage.dart';
import '../../../../app/services/saved_accounts.dart';
import '../../../../app/services/session_scope.dart';
import '../../../../app/services/session_service.dart';
import '../../data/models/user_settings.dart';
import '../../data/user_settings_repository.dart';

class UserSettingsController extends AsyncNotifier<UserSettings?> {
  @override
  FutureOr<UserSettings?> build() {
    ref.watch(sessionScopeProvider);
    // Ausência de perfil é um estado real. Retornar null evita que um
    // AsyncError de logout preserve os dados anteriores do Riverpod.
    if (SessionService.instance.isEnding) return null;
    return _loadProfile(SessionService.instance.revision);
  }

  Future<UserSettings?> _loadProfile(int revision) async {
    if (!await AuthStorage.instance.hasToken() ||
        !SessionService.instance.isCurrent(revision)) {
      return null;
    }
    final profile = await UserSettingsRepository.instance.getProfile();
    _remember(profile, revision);
    return profile;
  }

  /// Mantém nome/foto da conta na lista de contas deste aparelho.
  static void _remember(UserSettings? profile, int revision) {
    if (profile == null || !SessionService.instance.isCurrent(revision)) {
      return;
    }
    unawaited(
      SavedAccounts.instance
          .rememberCurrent(
            email: profile.email,
            name: profile.name,
            avatarUrl: profile.avatarUrl,
          )
          .catchError((_) {}),
    );
  }

  Future<void> saveProfile({
    required String name,
    required String email,
    required String preferredLanguage,
    required String defaultQuality,
    required bool autoplayEnabled,
    String? avatarUrl,
  }) async {
    final scope = ref.read(sessionScopeProvider);
    final current = state.value;
    if (current != null) state = AsyncValue.data(current);
    final updated = await AsyncValue.guard(
      () => UserSettingsRepository.instance.updateProfile(
        name: name,
        email: email,
        preferredLanguage: preferredLanguage,
        defaultQuality: defaultQuality,
        autoplayEnabled: autoplayEnabled,
        avatarUrl: avatarUrl,
      ),
    );
    if (ref.mounted && identical(scope, ref.read(sessionScopeProvider))) {
      state = updated;
      _remember(updated.value, SessionService.instance.revision);
    }
  }

  Future<void> updateAvatar(File avatarFile) async {
    final scope = ref.read(sessionScopeProvider);
    final current = state.value;
    if (current == null) return;

    final updated = await AsyncValue.guard(() async {
      final avatarUrl = await UserSettingsRepository.instance.updateAvatar(
        avatarFile,
      );
      return current.copyWith(avatarUrl: avatarUrl);
    });
    if (ref.mounted && identical(scope, ref.read(sessionScopeProvider))) {
      state = updated;
      _remember(updated.value, SessionService.instance.revision);
    }
  }
}

final userSettingsProvider =
    AsyncNotifierProvider<UserSettingsController, UserSettings?>(
      UserSettingsController.new,
    );
