import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/shorts/data/short_favorites_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _canalA = Canal(
  id: 'canal-a',
  slug: 'tv-sim-brasil',
  name: 'Canal A',
  logoUrl: 'asset:a.png',
  headerLogoUrl: null,
  color: '#111111',
  tagline: null,
  displayOrder: 1,
);

const _canalB = Canal(
  id: 'canal-b',
  slug: 'tv-sim-brasil',
  name: 'Canal B',
  logoUrl: 'asset:b.png',
  headerLogoUrl: null,
  color: '#222222',
  tagline: null,
  displayOrder: 2,
);

// O armazenamento é exercitado com dois IDs de contexto permitidos pela
// política atual; seleção de parceiros continua desativada no produto.
Future<void> seed(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues({
    'auth_has_token': true,
    'launcher_current_account': 'storage-test@example.com',
    ...values,
  });
  await PersonalDataStorage.instance.initializeLegacyOwner();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await seed({});
    await CanalStore.instance.clear();
  });

  test('favoritos de shorts ficam isolados entre dois canais', () async {
    await CanalStore.instance.select(_canalA);
    await ShortFavoritesStorage.instance.toggle('short-a-1');

    await CanalStore.instance.select(_canalB);
    await ShortFavoritesStorage.instance.toggle('short-b-1');

    expect(await ShortFavoritesStorage.instance.getIds(), {'short-b-1'});

    await CanalStore.instance.select(_canalA);
    expect(await ShortFavoritesStorage.instance.getIds(), {'short-a-1'});
  });

  test('clear() limpa só o canal ativo — precisa ser chamado ANTES de '
      'CanalStore.clear() (regressão da auditoria de 2026-08-14)', () async {
    await CanalStore.instance.select(_canalA);
    await ShortFavoritesStorage.instance.toggle('short-a-1');

    await CanalStore.instance.select(_canalB);
    await ShortFavoritesStorage.instance.toggle('short-b-1');

    await ShortFavoritesStorage.instance.clear();
    expect(await ShortFavoritesStorage.instance.getIds(), isEmpty);

    await CanalStore.instance.select(_canalA);
    expect(await ShortFavoritesStorage.instance.getIds(), {'short-a-1'});
  });
}
