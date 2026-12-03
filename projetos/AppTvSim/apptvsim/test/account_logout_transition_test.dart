import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/app/services/account_switcher.dart';
import 'package:apptvsim/features/account/presentation/pages/profile_settings_pages.dart';
import 'package:apptvsim/features/auth/presentation/pages/login_page.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ProfileSettingsController extends UserSettingsController {
  int buildCount = 0;
  void simulateSessionError() {
    state = AsyncError(Exception('sessão encerrada'), StackTrace.current);
  }

  @override
  Future<UserSettings> build() async {
    buildCount++;
    return const UserSettings(
      id: 'profile-theme-user',
      name: 'Sam',
      email: 'sam@example.com',
      subscriptionStatus: 'active',
      preferredLanguage: 'pt-BR',
      defaultQuality: 'auto',
      autoplayEnabled: true,
    );
  }
}

class _LogoutAdapter implements HttpClientAdapter {
  final completed = Completer<ResponseBody>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => options.path == '/auth/logout'
      ? await completed.future
      : ResponseBody.fromString('{}', 404);

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('logout não recarrega perfil nem exibe erro antes do login', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 1200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiClient.init();
    final adapter = _LogoutAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
    final controller = _ProfileSettingsController();
    final container = ProviderContainer(
      overrides: [userSettingsProvider.overrideWith(() => controller)],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: ProfileSettingsPage.routeName,
      routes: [
        GoRoute(
          path: ProfileSettingsPage.routeName,
          builder: (_, _) => const ProfileSettingsPage(),
        ),
        GoRoute(
          path: LoginPage.routeName,
          builder: (_, _) => const Scaffold(body: Text('Login de teste')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-menu-logout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-logout-confirm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // O app fica coberto ("Saindo…") enquanto o servidor responde.
    expect(AccountSwitcher.busy.value, 'Saindo…');
    // Uma requisição antiga do perfil falhando durante o logout não pode
    // recarregar o perfil nem mostrar erro.
    controller.simulateSessionError();
    await tester.pump();
    expect(find.text('Não foi possível carregar sua conta.'), findsNothing);
    adapter.completed.complete(ResponseBody.fromString('{}', 200));
    await tester.pumpAndSettle();
    expect(AccountSwitcher.busy.value, isNull);
    expect(find.text('Login de teste'), findsOneWidget);
    expect(controller.buildCount, 1);
  });
}
