import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:apptvsim/app/services/active_account_profile.dart';
import 'package:apptvsim/app/services/login_preferences.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/features/account/data/account_profiles_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedAdapter implements HttpClientAdapter {
  final started = Completer<void>();
  final response = Completer<ResponseBody>();
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) {
    started.complete();
    return response.future;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'auth_account_id': 'account-a',
      'auth_account_email': 'a@example.com',
    }),
  );
  for (final status in [404, 500]) {
    test(
      'profile endpoint $status is classified without inventing profiles',
      () async {
        final dio = Dio();
        final adapter = _DelayedAdapter();
        dio.httpClientAdapter = adapter;
        final future = AccountProfilesRepository(dio: dio).list();
        final assertion = expectLater(
          future,
          status == 404
              ? throwsA(isA<AccountProfilesUnavailable>())
              : throwsA(isA<DioException>()),
        );
        await adapter.started.future;
        adapter.response.complete(ResponseBody.fromString('{}', status));
        await assertion;
        expect(await ActiveAccountProfile.id(), isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('auth_account_email'), 'a@example.com');
        expect(prefs.getBool('auth_has_token'), isTrue);
      },
    );
  }
  test(
    'primary retains legacy data and download paths; additional profiles isolate both',
    () async {
      final store = PersonalDataStorage.instance;
      await store.update('search', (_) => ['original'], canalId: 'channel');
      final path = await store.fileScope(canalId: 'channel');
      await ActiveAccountProfile.select('primary', true);
      expect(await store.read('search', canalId: 'channel'), ['original']);
      expect(await store.fileScope(canalId: 'channel'), path);
      await SessionService.instance.changeProfile(
        () => ActiveAccountProfile.select('child', false),
      );
      expect(await store.read('search', canalId: 'channel'), isEmpty);
      expect(await store.fileScope(canalId: 'channel'), isNot(path));
      await store.update('search', (_) => ['child only'], canalId: 'channel');
      await SessionService.instance.changeProfile(
        () => ActiveAccountProfile.select('primary', true),
      );
      expect(await store.read('search', canalId: 'channel'), ['original']);
      expect(await store.fileScope(canalId: 'channel'), path);
    },
  );
  test(
    'selection survives logout metadata and is never inherited by another account',
    () async {
      await ActiveAccountProfile.select('child-a', false);
      final p = await SharedPreferences.getInstance();
      await p.setBool('auth_has_token', false);
      expect(await ActiveAccountProfile.id(), isNull);
      await p.setBool('auth_has_token', true);
      await p.setString('auth_account_id', 'account-b');
      expect(await ActiveAccountProfile.id(), isNull);
      await p.setString('auth_account_id', 'account-a');
      expect(await ActiveAccountProfile.id(), 'child-a');
    },
  );
  test(
    'late list response cannot populate a different profile session',
    () async {
      final dio = Dio();
      final adapter = _DelayedAdapter();
      dio.httpClientAdapter = adapter;
      final future = AccountProfilesRepository(dio: dio).list();
      final assertion = expectLater(future, throwsStateError);
      await adapter.started.future;
      await SessionService.instance.changeProfile(
        () => ActiveAccountProfile.select('child', false),
      );
      adapter.response.complete(
        ResponseBody.fromString(
          jsonEncode({'data': []}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      await assertion;
    },
  );
  test(
    'remember-email opt-out clears the saved value and never stores passwords',
    () async {
      expect(await LoginPreferences.email(), isNull);
      await LoginPreferences.setEnabled(true, email: 'a@example.com');
      expect(await LoginPreferences.email(), 'a@example.com');
      await LoginPreferences.setEnabled(false);
      expect(await LoginPreferences.email(), isNull);
      expect(
        (await SharedPreferences.getInstance()).getKeys().where(
          (k) => k.contains('remembered_login'),
        ),
        isEmpty,
      );
    },
  );
  test(
    'late primary bootstrap cannot overwrite a newly selected profile',
    () async {
      final revision = SessionService.instance.revision;
      await SessionService.instance.changeProfile(
        () => ActiveAccountProfile.select('child', false),
      );
      await expectLater(
        ActiveAccountProfile.select(
          'primary',
          true,
          expectedRevision: revision,
        ),
        throwsStateError,
      );
      expect(await ActiveAccountProfile.id(), 'child');
    },
  );
  test('account deletion clears local namespaces of every profile', () async {
    final store = PersonalDataStorage.instance;
    await store.update('watchlist', (_) => ['primary']);
    await ActiveAccountProfile.select('child', false);
    await store.update('watchlist', (_) => ['child']);
    await store.deleteCurrentAccount();
    expect(await store.read('watchlist'), isEmpty);
    await ActiveAccountProfile.select('primary', true);
    expect(await store.read('watchlist'), isEmpty);
  });
}
