import 'dart:async';

import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedStorage extends TestFlutterSecureStoragePlatform {
  _DelayedStorage() : super({});
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async {
    if (key == 'access_token' && value == 'delayed') {
      started.complete();
      await release.future;
    }
    await super.write(key: key, value: value, options: options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await PersonalDataStorage.instance.initializeLegacyOwner();
  });

  test(
    'logout espera gravação iniciada e nenhuma credencial ressurge depois',
    () async {
      final storage = _DelayedStorage();
      FlutterSecureStoragePlatform.instance = storage;
      final write = expectLater(
        AuthStorage.instance.saveTokens(
          accessToken: 'delayed',
          refreshToken: 'old-refresh',
          expiresIn: 3600,
          isAdmin: true,
          adminRole: 'editor',
          accountId: 'a',
          accountEmail: 'a@example.com',
        ),
        throwsStateError,
      );
      await storage.started.future;
      final logout = SessionService.instance.endSession();
      storage.release.complete();
      await Future.wait([write, logout]);
      expect(await AuthStorage.instance.hasToken(), isFalse);
      expect(await AuthStorage.instance.getAccessToken(), isNull);
      expect(await AuthStorage.instance.getRefreshToken(), isNull);
      expect(await AuthStorage.instance.isAdmin(), isFalse);
      expect(
        (await SharedPreferences.getInstance()).getString('auth_account_id'),
        isNull,
      );
    },
  );

  test(
    'fila descarta gravação antiga ainda não iniciada e continua utilizável',
    () async {
      final storage = _DelayedStorage();
      FlutterSecureStoragePlatform.instance = storage;
      final first = expectLater(
        AuthStorage.instance.saveTokens(
          accessToken: 'delayed',
          refreshToken: 'r',
          expiresIn: 3600,
        ),
        throwsStateError,
      );
      await storage.started.future;
      final second = expectLater(
        AuthStorage.instance.saveTokens(
          accessToken: 'queued',
          refreshToken: 'r',
          expiresIn: 3600,
        ),
        throwsStateError,
      );
      final logout = SessionService.instance.endSession();
      storage.release.complete();
      await Future.wait([first, second, logout]);
      expect(await AuthStorage.instance.getAccessToken(), isNull);
      await AuthStorage.instance.saveTokens(
        accessToken: 'new',
        refreshToken: 'new-r',
        expiresIn: 3600,
      );
      expect(await AuthStorage.instance.getAccessToken(), 'new');
    },
  );
}
