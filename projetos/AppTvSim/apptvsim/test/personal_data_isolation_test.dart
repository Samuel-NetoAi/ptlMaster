import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:apptvsim/app/services/session_service.dart';
import 'package:apptvsim/features/auth/data/launcher_profile_store.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/shorts/data/short_favorites_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const canal = Canal(
  id: 'primary-id',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: '',
  headerLogoUrl: null,
  color: '#111111',
  tagline: null,
  displayOrder: 1,
);

Future<void> login(String id, {String? email}) async {
  await AuthStorage.instance.saveTokens(
    accessToken: 'access-$id',
    refreshToken: 'refresh-$id',
    expiresIn: 3600,
    isAdmin: false,
    accountId: id,
    accountEmail: email ?? '$id@example.com',
  );
  await LauncherProfileStore.instance.beginAuthenticatedSession(
    email ?? '$id@example.com',
  );
  await CanalStore.instance.select(canal);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await CanalStore.instance.clear();
    await PersonalDataStorage.instance.initializeLegacyOwner();
  });

  test(
    'A e B não compartilham dados; voltar para A preserva todos os canais',
    () async {
      await login('a');
      await SearchHistoryStorage.instance.saveSearch('busca A');
      await ShortFavoritesStorage.instance.toggle('short-a');
      for (final kind in ['watchlist', 'downloads', 'shorts', 'search']) {
        await PersonalDataStorage.instance.update(
          kind,
          (_) => ['a-one'],
          canalId: 'one',
        );
        await PersonalDataStorage.instance.update(
          kind,
          (_) => ['a-two'],
          canalId: 'two',
        );
      }
      await SessionService.instance.endSession();
      await login('b');
      expect(await SearchHistoryStorage.instance.getRecentSearches(), isEmpty);
      expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
      for (final kind in ['watchlist', 'downloads', 'shorts', 'search']) {
        expect(
          await PersonalDataStorage.instance.read(kind, canalId: 'one'),
          isEmpty,
        );
        await PersonalDataStorage.instance.update(
          kind,
          (_) => ['b-one'],
          canalId: 'one',
        );
      }
      await SessionService.instance.endSession();
      await login('a');
      expect(await SearchHistoryStorage.instance.getRecentSearches(), [
        'busca A',
      ]);
      expect(await ShortFavoritesStorage.instance.getIds(), {'short-a'});
      for (final kind in ['watchlist', 'downloads', 'shorts', 'search']) {
        expect(await PersonalDataStorage.instance.read(kind, canalId: 'one'), [
          'a-one',
        ]);
        expect(await PersonalDataStorage.instance.read(kind, canalId: 'two'), [
          'a-two',
        ]);
      }
    },
  );

  test('UUID mantém dados mesmo quando o e-mail da conta muda', () async {
    await login('a');
    await ShortFavoritesStorage.instance.toggle('saved');
    await SessionService.instance.endSession();
    await login('a', email: 'novo@example.com');
    expect(await ShortFavoritesStorage.instance.getIds(), {'saved'});
  });

  test('toggle simultâneo não perde favoritos', () async {
    await login('a');
    await Future.wait(
      List.generate(
        20,
        (i) => ShortFavoritesStorage.instance.toggle('short-$i'),
      ),
    );
    expect((await ShortFavoritesStorage.instance.getIds()).length, 20);
    await Future.wait(
      List.generate(
        20,
        (i) => ShortFavoritesStorage.instance.toggle('short-$i'),
      ),
    );
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
  });

  test('gravação pendente ao sair não atinge a conta seguinte', () async {
    await login('a');
    final pending = ShortFavoritesStorage.instance.toggle('late-a');
    await SessionService.instance.endSession();
    await pending;
    await login('b');
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
  });

  test(
    'exclusão remove todos os canais da conta, preservando outra conta',
    () async {
      await login('b');
      await PersonalDataStorage.instance.update(
        'shorts',
        (_) => ['keep-b'],
        canalId: 'two',
      );
      await SessionService.instance.endSession();
      await login('a');
      for (final channel in ['one', 'two']) {
        await PersonalDataStorage.instance.update(
          'shorts',
          (_) => ['delete-a'],
          canalId: channel,
        );
      }
      await SessionService.instance.endSession(deleteAccountData: true);
      await login('a');
      for (final channel in ['one', 'two']) {
        expect(
          await PersonalDataStorage.instance.read('shorts', canalId: channel),
          isEmpty,
        );
      }
      await SessionService.instance.endSession();
      await login('b');
      expect(
        await PersonalDataStorage.instance.read('shorts', canalId: 'two'),
        ['keep-b'],
      );
    },
  );

  test(
    'legado sem dono não é herdado pela primeira conta que entrar',
    () async {
      SharedPreferences.setMockInitialValues({
        'short_favorite_ids_v1_primary-id': ['unknown'],
      });
      await PersonalDataStorage.instance.initializeLegacyOwner();
      await login('a');
      expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
    },
  );

  test('legado conhecido migra todos os canais antes do logout', () async {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'launcher_current_account': 'a@example.com',
      'short_favorite_ids_v1_primary-id': ['legacy-a'],
      'short_favorite_ids_v1_other': ['legacy-other'],
    });
    await PersonalDataStorage.instance.initializeLegacyOwner();
    await CanalStore.instance.select(canal);
    // Simula upgrade com sessão antiga sem UUID e logout antes de abrir shorts.
    await SessionService.instance.endSession();
    await login('b');
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
    await SessionService.instance.endSession();
    await login('a');
    expect(await ShortFavoritesStorage.instance.getIds(), {'legacy-a'});
    expect(
      await PersonalDataStorage.instance.read('shorts', canalId: 'other'),
      ['legacy-other'],
    );
  });

  test('conta A legada não é atribuída ao login B', () async {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'launcher_current_account': 'a@example.com',
      'short_favorite_ids_v1_primary-id': ['legacy-a'],
    });
    await PersonalDataStorage.instance.initializeLegacyOwner();
    await login('b');
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);
    await SessionService.instance.endSession();
    await login('a');
    expect(await ShortFavoritesStorage.instance.getIds(), {'legacy-a'});
  });

  test(
    'conta autenticada sem identidade conhecida não lê ou grava como visitante',
    () async {
      await PersonalDataStorage.instance.update(
        'shorts',
        (_) => ['guest'],
        canalId: 'one',
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('auth_has_token', true);
      expect(
        await PersonalDataStorage.instance.read('shorts', canalId: 'one'),
        isEmpty,
      );
      await PersonalDataStorage.instance.update(
        'shorts',
        (_) => ['unknown-account'],
        canalId: 'one',
      );
      await prefs.setBool('auth_has_token', false);
      expect(
        await PersonalDataStorage.instance.read('shorts', canalId: 'one'),
        ['guest'],
      );
    },
  );

  test(
    'id da instalação é preservado no logout e refresh mantém UUID da conta',
    () async {
      await login('a');
      final device = await AuthStorage.instance.getOrCreateDeviceId();
      await ShortFavoritesStorage.instance.toggle('saved');
      await AuthStorage.instance.saveTokens(
        accessToken: 'renewed',
        refreshToken: 'r-a',
        expiresIn: 3600,
      );
      expect(await ShortFavoritesStorage.instance.getIds(), {'saved'});
      await SessionService.instance.endSession();
      expect(await AuthStorage.instance.getOrCreateDeviceId(), device);
    },
  );
  test(
    'migração prefere formato por canal em vez do global mais antigo',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_has_token': true,
        'launcher_current_account': 'a@example.com',
        'watchlist_content_ids': ['old-global'],
        'watchlist_content_ids_v2_primary-id': ['new-channel'],
      });
      await PersonalDataStorage.instance.initializeLegacyOwner();
      await CanalStore.instance.select(canal);
      expect(
        await PersonalDataStorage.instance.read('watchlist', canalId: canal.id),
        ['new-channel'],
      );
    },
  );
}
