import 'package:apptvsim/app/services/watchlist_storage.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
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

  test('favoritos ficam isolados entre dois canais', () async {
    await CanalStore.instance.select(_canalA);
    await WatchlistStorage.instance.saveIds(['filme-a']);

    await CanalStore.instance.select(_canalB);
    await WatchlistStorage.instance.saveIds(['filme-b']);

    expect(await WatchlistStorage.instance.getIds(), ['filme-b']);

    await CanalStore.instance.select(_canalA);
    expect(await WatchlistStorage.instance.getIds(), ['filme-a']);
  });

  test(
    'sem canal selecionado, usa namespace próprio sem regravar chave legada',
    () async {
      await WatchlistStorage.instance.saveIds(['sem-canal']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('watchlist_content_ids'), isNull);
      expect(await WatchlistStorage.instance.getIds(), ['sem-canal']);
    },
  );

  group('migração determinística (achado do inventário de mocks, 2026-08-06)', () {
    test(
      'migra a chave legada pro canal ativo no boot, uma única vez',
      () async {
        await seed({
          'watchlist_content_ids': ['filme-antigo'],
        });
        await CanalStore.instance.select(_canalA);

        await WatchlistStorage.instance.migrateLegacyDataIfNeeded();

        expect(await WatchlistStorage.instance.getIds(), ['filme-antigo']);
      },
    );

    test('um canal diferente do que tinha o dado legado NUNCA herda esse dado '
        '— é exatamente o vazamento que motivou esta correção (favoritos da '
        'TV Sim aparecendo na Biblioteca de um canal-parceiro)', () async {
      await seed({
        'watchlist_content_ids': ['filme-antigo-da-tv-sim'],
      });
      await CanalStore.instance.select(_canalA);
      await WatchlistStorage.instance.migrateLegacyDataIfNeeded();

      await CanalStore.instance.select(_canalB);
      expect(await WatchlistStorage.instance.getIds(), isEmpty);
    });

    test(
      'sem canal no boot, o legado permanece no namespace primário e resolve ao selecionar',
      () async {
        await seed({
          'watchlist_content_ids': ['filme-antigo'],
        });

        await WatchlistStorage.instance.migrateLegacyDataIfNeeded();

        await CanalStore.instance.select(_canalA);
        expect(await WatchlistStorage.instance.getIds(), ['filme-antigo']);

        await WatchlistStorage.instance.migrateLegacyDataIfNeeded();
        expect(await WatchlistStorage.instance.getIds(), ['filme-antigo']);
      },
    );

    test(
      'só migra uma vez — não sobrescreve escrita nova do canal numa 2ª chamada',
      () async {
        await seed({
          'watchlist_content_ids': ['filme-antigo'],
        });
        await CanalStore.instance.select(_canalA);
        await WatchlistStorage.instance.migrateLegacyDataIfNeeded();
        await WatchlistStorage.instance.saveIds(['filme-novo']);

        await WatchlistStorage.instance.migrateLegacyDataIfNeeded();

        expect(await WatchlistStorage.instance.getIds(), ['filme-novo']);
      },
    );
  });
}
