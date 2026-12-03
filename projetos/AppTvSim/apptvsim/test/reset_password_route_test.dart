import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/auth/presentation/pages/login_page.dart';
import 'package:apptvsim/features/auth/presentation/pages/reset_password_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regressão do achado da auditoria de 2026-08-14: `state.extra as String`
/// sem fallback em `/reset-password` derrubava o app com `TypeError` sempre
/// que a rota era (re)construída sem `extra` — reload de página no web,
/// restauração de estado no Android, ou qualquer navegação direta pra essa
/// URL. O guard em `AppRouter.router`'s `redirect` agora intercepta antes de
/// a página tentar o cast.
void main() {
  setUpAll(ApiClient.init);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({
      'auth_has_token': false,
      'has_seen_onboarding': true,
    });
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.dark(),
          routerConfig: AppRouter.router,
        ),
      ),
    );
    await tester.runAsync(() async {
      while (AppRouter.authNotifier.isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> goAndSettle(
    WidgetTester tester,
    String location, {
    Object? extra,
  }) async {
    AppRouter.router.go(location, extra: extra);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  testWidgets(
    'abrir /reset-password sem extra não derruba o app — volta pro login',
    (tester) async {
      await pumpApp(tester);

      await goAndSettle(tester, ResetPasswordPage.routeName);

      expect(tester.takeException(), isNull);
      expect(find.byType(ResetPasswordPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    },
  );

  testWidgets(
    'abrir /reset-password com e-mail em extra funciona normalmente',
    (tester) async {
      await pumpApp(tester);

      await goAndSettle(
        tester,
        ResetPasswordPage.routeName,
        extra: 'ana@example.com',
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ResetPasswordPage), findsOneWidget);
      expect(find.textContaining('ana@example.com'), findsOneWidget);
    },
  );
}
