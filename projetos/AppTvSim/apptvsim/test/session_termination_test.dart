import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/downloads_storage.dart';
import 'package:apptvsim/app/services/pending_deep_link.dart';
import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/app/services/watchlist_storage.dart';
import 'package:apptvsim/features/account/data/user_settings_repository.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/auth/data/launcher_profile_store.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/shorts/data/short_favorites_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _canal = Canal(
  id: 'canal-1',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: '',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 1,
);

class _SessionAdapter implements HttpClientAdapter {
  int logoutStatus = 204;
  int deleteStatus = 204;
  int refreshStatus = 401;
  int profileCalls = 0;
  int logoutCalls = 0;
  int refreshCalls = 0;
  String profileName = 'Conta A';
  Completer<void>? logoutGate;
  final logoutStarted = Completer<void>();
  Completer<void>? refreshGate;
  Completer<void>? profileGate;
  final refreshStarted = Completer<void>();
  final profileStarted = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/logout') {
      logoutCalls++;
      if (!logoutStarted.isCompleted) logoutStarted.complete();
      await logoutGate?.future;
      return _json(logoutStatus, {});
    }
    if (options.path == '/user/account') return _json(deleteStatus, {});
    if (options.path == '/auth/refresh') {
      refreshCalls++;
      if (!refreshStarted.isCompleted) refreshStarted.complete();
      await refreshGate?.future;
      return _json(refreshStatus, {
        'data': {'access_token': 'renewed', 'expires_in': 3600},
      });
    }
    if (options.path == '/user/profile') {
      profileCalls++;
      final name = profileName;
      if (!profileStarted.isCompleted) profileStarted.complete();
      await profileGate?.future;
      return _json(200, {
        'data': {
          'id': name,
          'name': name,
          'email': 'test@example.com',
          'subscription_status': 'active',
          'is_admin': true,
          'admin_role': 'editor',
        },
      });
    }
    return _json(401, {});
  }

  ResponseBody _json(int status, Map<String, dynamic> data) =>
      ResponseBody.fromString(
        jsonEncode(data),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _SessionAdapter adapter;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'has_seen_onboarding': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    await AuthStorage.instance.saveTokens(
      accessToken: 'access-a',
      refreshToken: 'refresh-a',
      expiresIn: 3600,
    );
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
    AppRouter.authNotifier.setAuthenticated(true);
    await CanalStore.instance.select(_canal);
    await LauncherProfileStore.instance.beginAuthenticatedSession(
      'a@example.com',
    );
    await SearchHistoryStorage.instance.saveSearch(
      'busca da conta A',
      scope: _canal.id,
    );
    await SearchHistoryStorage.instance.saveSearch('busca legada A');
    await WatchlistStorage.instance.saveIds(['vod-a']);
    await DownloadsStorage.instance.removeEpisode('ep-a');
    await ShortFavoritesStorage.instance.toggle('short-a');
    PendingDeepLink.shortId = 'short-a';
    ApiClient.init();
    adapter = _SessionAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  Future<void> expectCleanSession() async {
    expect(await AuthStorage.instance.getAccessToken(), isNull);
    expect(await AuthStorage.instance.getRefreshToken(), isNull);
    expect(await AuthStorage.instance.hasToken(), isFalse);
    expect(AppRouter.authNotifier.isAuthenticated, isFalse);
    expect(CanalStore.instance.current, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('launcher_current_account'), isNull);
    expect(PendingDeepLink.shortId, isNull);
    expect(
      await SearchHistoryStorage.instance.getRecentSearches(scope: _canal.id),
      isEmpty,
    );
    expect(await SearchHistoryStorage.instance.getRecentSearches(), isEmpty);
    // Reselect apenas para inspecionar as chaves que dependem do canal.
    await CanalStore.instance.select(_canal);
    expect(await WatchlistStorage.instance.getIds(), isEmpty);
    expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), isEmpty);
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
    await CanalStore.instance.clear();
  }

  for (final status in [204, 401, 503]) {
    test(
      'logout HTTP $status executa limpeza local completa sem refresh',
      () async {
        adapter.logoutStatus = status;
        await UserSettingsRepository.instance.logout();
        expect(adapter.logoutCalls, 1);
        expect(adapter.refreshCalls, 0);
        await expectCleanSession();
      },
    );
  }

  test('sessão rejeitada pelo refresh usa a mesma limpeza', () async {
    await expectLater(
      ApiClient.instance.dio.get<dynamic>('/private'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.refreshCalls, 1);
    await expectCleanSession();
  });

  test(
    'exclusão confirmada limpa sessão sem POST de logout adicional',
    () async {
      await UserSettingsRepository.instance.deleteAccount(
        currentPassword: 'test-password',
      );
      expect(adapter.logoutCalls, 0);
      await expectCleanSession();
    },
  );

  test('exclusão recusada mantém sessão e dados', () async {
    adapter.deleteStatus = 422;
    await expectLater(
      UserSettingsRepository.instance.deleteAccount(currentPassword: 'wrong'),
      throwsA(anything),
    );
    expect(await AuthStorage.instance.getAccessToken(), 'access-a');
    expect(await ShortFavoritesStorage.instance.getIds(), {'short-a'});
    expect(AppRouter.authNotifier.isAuthenticated, isTrue);
  });

  test('encerramentos simultâneos compartilham uma limpeza', () async {
    final revision = SessionService.instance.revision;
    final first = SessionService.instance.endSession();
    final second = SessionService.instance.endSession();
    expect(identical(first, second), isTrue);
    await Future.wait([first, second]);
    expect(SessionService.instance.revision, revision + 1);
    await expectCleanSession();
  });

  for (final exit in ['logout', 'refresh rejeitado', 'exclusão']) {
    test('matriz A → $exit → B → A separa e preserva dados próprios', () async {
      Future<void> enter(String account) async {
        await AuthStorage.instance.saveTokens(
          accessToken: 'access-$account',
          refreshToken: 'refresh-$account',
          expiresIn: 3600,
          isAdmin: false,
          accountId: 'uuid-$account',
          accountEmail: '$account@example.com',
        );
        await LauncherProfileStore.instance.beginAuthenticatedSession(
          '$account@example.com',
        );
        AppRouter.authNotifier.setAuthenticated(true);
        await CanalStore.instance.select(_canal);
      }

      Future<void> expectData(String? account) async {
        expect(
          await WatchlistStorage.instance.getIds(),
          account == null ? <String>[] : ['vod-$account'],
        );
        expect(
          await ShortFavoritesStorage.instance.getIds(),
          account == null ? <String>{} : {'short-$account'},
        );
        expect(
          await SearchHistoryStorage.instance.getRecentSearches(
            scope: _canal.id,
          ),
          account == null
              ? <String>[]
              : account == 'a'
              ? ['busca legada A', 'busca da conta A']
              : ['busca da conta B'],
        );
      }

      // Simula a identidade canônica devolvida pelo login; HTTP é fictício.
      await enter('a');
      await expectData('a');
      if (exit == 'logout') {
        await UserSettingsRepository.instance.logout();
      } else if (exit == 'exclusão') {
        await UserSettingsRepository.instance.deleteAccount(
          currentPassword: 'test-password',
        );
      } else {
        adapter.refreshGate = Completer<void>();
        final requests = List.generate(
          3,
          (_) => expectLater(
            ApiClient.instance.dio.get<dynamic>('/private'),
            throwsA(isA<DioException>()),
          ),
        );
        await adapter.refreshStarted.future;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        adapter.refreshGate!.complete();
        await Future.wait(requests);
        expect(adapter.refreshCalls, 1);
      }
      await expectCleanSession();
      await enter('b');
      await expectData(null);
      await WatchlistStorage.instance.saveIds(['vod-b']);
      await ShortFavoritesStorage.instance.toggle('short-b');
      await SearchHistoryStorage.instance.saveSearch(
        'busca da conta B',
        scope: _canal.id,
      );
      await UserSettingsRepository.instance.logout();
      await enter('a');
      await expectData(exit == 'exclusão' ? null : 'a');
      await UserSettingsRepository.instance.logout();
      await enter('b');
      await expectData('b');
    });
  }

  for (final status in [200, 401]) {
    test(
      'refresh atrasado HTTP $status não restaura nem encerra a próxima sessão',
      () async {
        adapter.refreshStatus = status;
        adapter.refreshGate = Completer<void>();
        final request = expectLater(
          ApiClient.instance.dio.get<dynamic>('/private'),
          throwsA(isA<DioException>()),
        );
        await adapter.refreshStarted.future;
        await SessionService.instance.endSession();
        await AuthStorage.instance.saveTokens(
          accessToken: 'access-b',
          refreshToken: 'refresh-b',
          expiresIn: 3600,
        );
        AppRouter.authNotifier.setAuthenticated(true);
        adapter.refreshGate!.complete();
        await request;
        expect(await AuthStorage.instance.getAccessToken(), 'access-b');
        expect(await AuthStorage.instance.getRefreshToken(), 'refresh-b');
        expect(AppRouter.authNotifier.isAuthenticated, isTrue);
      },
    );
  }

  test('resposta de logout antiga não limpa uma nova sessão', () async {
    adapter.logoutGate = Completer<void>();
    final logout = UserSettingsRepository.instance.logout();
    await adapter.logoutStarted.future;
    await SessionService.instance.endSession();
    await AuthStorage.instance.saveTokens(
      accessToken: 'access-b',
      refreshToken: 'refresh-b',
      expiresIn: 3600,
    );
    AppRouter.authNotifier.setAuthenticated(true);
    adapter.logoutGate!.complete();
    await logout;
    expect(await AuthStorage.instance.getAccessToken(), 'access-b');
    expect(await AuthStorage.instance.getRefreshToken(), 'refresh-b');
    expect(AppRouter.authNotifier.isAuthenticated, isTrue);
  });

  test(
    'perfil em cache é invalidado sem tela de logout e não vaza para próximo login',
    () async {
      final container = ProviderContainer(retry: (_, _) => null);
      addTearDown(container.dispose);
      expect(
        (await container.read(userSettingsProvider.future))!.name,
        'Conta A',
      );
      await SessionService.instance.endSession();
      expect(await container.read(userSettingsProvider.future), isNull);
      expect(container.read(userSettingsProvider).value, isNull);
      expect(
        adapter.profileCalls,
        1,
        reason: 'não consultar perfil sem sessão',
      );
      adapter.profileName = 'Conta B';
      await AuthStorage.instance.saveTokens(
        accessToken: 'access-b',
        refreshToken: 'refresh-b',
        expiresIn: 3600,
      );
      AppRouter.authNotifier.setAuthenticated(true);
      expect(
        (await container.read(userSettingsProvider.future))!.name,
        'Conta B',
      );
      expect(adapter.profileCalls, 2);
    },
  );

  test(
    'perfil atrasado não restaura permissões administrativas após logout',
    () async {
      adapter.profileGate = Completer<void>();
      final request = expectLater(
        UserSettingsRepository.instance.getProfile(),
        throwsA(anything),
      );
      await adapter.profileStarted.future;
      await SessionService.instance.endSession();
      adapter.profileGate!.complete();
      await request;
      expect(await AuthStorage.instance.isAdmin(), isFalse);
      expect(await AuthStorage.instance.getAdminRole(), isNull);
    },
  );
}
