import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/app/services/post_auth_navigation.dart';
import 'package:apptvsim/features/auth/presentation/pages/login_page.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/home/presentation/pages/main_shell_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'sessão sem nome entra na TV Sim enquanto launcher está desativado',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_has_token': true,
        'auth_account_id': 'test-account',
        'has_seen_onboarding': true,
      });
      await CanalStore.instance.clear();
      final resolution = await resolveAuthenticatedLaunchTarget();
      expect(resolution.target, AuthenticatedLaunchTarget.mainShell);
      expect(resolution.canal, isNull);
      expect(
        authenticationRedirectFor(
          isAuthenticated: true,
          location: LoginPage.routeName,
        ),
        MainShellPage.routeName,
      );
    },
  );
}
