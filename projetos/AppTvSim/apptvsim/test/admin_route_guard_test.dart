import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AppRouter.router e AppRouter.authNotifier são singletons estáticos —
/// inicializam uma única vez por isolate, na primeira vez que são
/// referenciados. Por isso o SharedPreferences mock precisa estar pronto
/// ANTES do primeiro acesso, e o teste de "vira admin" muda o valor direto
/// na instância viva (não recria o singleton) — o que também prova que o
/// guard lê o estado fresco a cada navegação, não um valor cacheado.
void main() {
  setUpAll(ApiClient.init);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'expires_at': DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String(),
      'has_seen_onboarding': true,
      'auth_is_admin': false,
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
    // Aguarda AuthNotifier._init() (lê SharedPreferences) e o redirect
    // inicial do Splash resolverem.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
  }

  // O redirect assíncrono (leitura de SharedPreferences) às vezes precisa
  // de mais de um frame pra resolver e reconstruir a árvore — um único
  // pump depois do go() é insuficiente e intermitente.
  Future<void> goAndSettle(WidgetTester tester, String location) async {
    AppRouter.router.go(location);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 600));
    }
  }

  testWidgets(
    'usuário não-admin é redirecionado ao tentar abrir /admin/dashboard',
    (tester) async {
      await pumpApp(tester);
      await goAndSettle(tester, AdminDashboardPage.routeName);

      expect(find.text('Painel Admin'), findsNothing);
    },
  );

  testWidgets('usuário admin acessa /admin/dashboard normalmente', (
    tester,
  ) async {
    await pumpApp(tester);

    // Muda o estado na instância viva do SharedPreferences — sem recriar
    // o singleton do AuthNotifier — pra provar que o guard não cacheia.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auth_is_admin', true);

    await goAndSettle(tester, AdminDashboardPage.routeName);

    expect(find.text('Painel Admin'), findsOneWidget);
  });
}
