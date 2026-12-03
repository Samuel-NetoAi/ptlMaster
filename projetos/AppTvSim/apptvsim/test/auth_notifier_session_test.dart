import 'package:apptvsim/app/services/auth_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AuthNotifier> loadSession(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final notifier = AuthNotifier();
  addTearDown(notifier.dispose);
  for (var i = 0; i < 100 && notifier.isLoading; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(notifier.isLoading, isFalse);
  return notifier;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'reabrir com access token expirado preserva sessão para refresh pela API',
    () async {
      final notifier = await loadSession({
        'auth_has_token': true,
        'has_seen_onboarding': true,
        'expires_at': DateTime.now()
            .subtract(const Duration(days: 1))
            .toIso8601String(),
      });
      expect(notifier.isAuthenticated, isTrue);
      expect(notifier.hasSeenOnboarding, isTrue);
    },
  );

  test('ausência de data local não exige login se há sessão salva', () async {
    final notifier = await loadSession({'auth_has_token': true});
    expect(notifier.isAuthenticated, isTrue);
    // A rejeição definitiva da API continua podendo encerrar a sessão.
    notifier.setAuthenticated(false);
    expect(notifier.isAuthenticated, isFalse);
  });

  test('sem sessão salva continua desautenticado', () async {
    final notifier = await loadSession({'has_seen_onboarding': true});
    expect(notifier.isAuthenticated, isFalse);
  });
}
