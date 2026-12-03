import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/saved_accounts.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _login(String id, String email, String token) =>
    AuthStorage.instance.saveTokens(
      accessToken: 'access-$token',
      refreshToken: 'refresh-$token',
      expiresIn: 3600,
      isAdmin: false,
      accountId: id,
      accountEmail: email,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SavedAccounts.instance = SavedAccounts();
  });

  test('lembra a conta ativa com nome e foto, mais recente primeiro', () async {
    await _login('a', 'a@example.com', 'a');
    await SavedAccounts.instance.rememberCurrent(name: 'Ana');
    await _login('b', 'b@example.com', 'b');
    await SavedAccounts.instance.rememberCurrent(
      name: 'Bia',
      avatarUrl: 'https://img/b.png',
    );

    final accounts = await SavedAccounts.instance.load();
    expect(accounts.map((a) => a.key), ['b', 'a']);
    expect(accounts.first.avatarUrl, 'https://img/b.png');
    expect(accounts.last.displayName, 'Ana');

    // A lista sobrevive a reabrir o app.
    SavedAccounts.instance = SavedAccounts();
    expect((await SavedAccounts.instance.load()).length, 2);
  });

  test('sessão estacionada volta igual e só uma vez', () async {
    await _login('a', 'a@example.com', 'a');
    expect(await SavedAccounts.instance.parkCurrent(), isTrue);
    expect(await SavedAccounts.instance.hasParkedSession('a'), isTrue);

    final session = await SavedAccounts.instance.takeParkedSession('a');
    expect(session?['access_token'], 'access-a');
    expect(session?['refresh_token'], 'refresh-a');
    expect(session?['account_email'], 'a@example.com');
    expect(await SavedAccounts.instance.hasParkedSession('a'), isFalse);
  });

  test('trocar de conta instala a outra sessão sem novo login', () async {
    await _login('a', 'a@example.com', 'a');
    await SavedAccounts.instance.rememberCurrent(name: 'Ana');
    await SavedAccounts.instance.parkCurrent();
    await _login('b', 'b@example.com', 'b');
    await SavedAccounts.instance.rememberCurrent(name: 'Bia');

    final revision = SessionService.instance.revision;
    await SavedAccounts.instance.parkCurrent();
    final session = await SavedAccounts.instance.takeParkedSession('a');
    await SessionService.instance.replaceSession(
      () => AuthStorage.instance.restoreSession(session!),
    );

    // Requisições da conta B ficam obsoletas pela revisão nova.
    expect(SessionService.instance.revision, greaterThan(revision));
    expect(SessionService.instance.isEnding, isFalse);
    expect(await AuthStorage.instance.getAccessToken(), 'access-a');
    expect(await AuthStorage.instance.getRefreshToken(), 'refresh-a');
    expect(await AuthStorage.instance.getAccountId(), 'a');
    expect(await AuthStorage.instance.hasToken(), isTrue);
    expect(await SavedAccounts.currentKey(), 'a');
    // B ficou guardada para voltar depois.
    expect(await SavedAccounts.instance.hasParkedSession('b'), isTrue);
  });

  test('esquecer remove da lista e apaga a sessão guardada', () async {
    await _login('a', 'a@example.com', 'a');
    await SavedAccounts.instance.rememberCurrent(name: 'Ana');
    await SavedAccounts.instance.parkCurrent();

    await SavedAccounts.instance.forget('a');
    expect(await SavedAccounts.instance.load(), isEmpty);
    expect(await SavedAccounts.instance.hasParkedSession('a'), isFalse);
  });

  test('excluir a conta tira ela do aparelho', () async {
    await _login('a', 'a@example.com', 'a');
    await SavedAccounts.instance.rememberCurrent(name: 'Ana');
    await SessionService.instance.endSession(deleteAccountData: true);
    expect(await SavedAccounts.instance.load(), isEmpty);
  });
}
