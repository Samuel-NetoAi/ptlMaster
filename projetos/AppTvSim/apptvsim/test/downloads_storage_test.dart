import 'package:apptvsim/app/services/downloads_storage.dart';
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

  test(
    'episódios removidos de "Baixados" ficam isolados entre dois canais',
    () async {
      await CanalStore.instance.select(_canalA);
      await DownloadsStorage.instance.removeEpisode('ep-a');

      await CanalStore.instance.select(_canalB);
      await DownloadsStorage.instance.removeEpisode('ep-b');

      expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {'ep-b'});

      await CanalStore.instance.select(_canalA);
      expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {'ep-a'});
    },
  );

  test('clear() limpa só o canal ativo, mesmo com outro canal também com dados '
      '(regressão da auditoria de 2026-08-14: precisa ser chamado ANTES de '
      'CanalStore.clear() — depois disso não há mais como saber qual canal '
      'limpar)', () async {
    await CanalStore.instance.select(_canalA);
    await DownloadsStorage.instance.removeEpisode('ep-a');

    await CanalStore.instance.select(_canalB);
    await DownloadsStorage.instance.removeEpisode('ep-b');

    await DownloadsStorage.instance.clear();
    expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), isEmpty);

    await CanalStore.instance.select(_canalA);
    expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {'ep-a'});
  });

  group('migração determinística (achado do inventário de mocks, 2026-08-06)', () {
    test(
      'migra a chave legada pro canal ativo no boot, uma única vez',
      () async {
        await seed({
          'removed_downloaded_episode_ids': ['ep-antigo'],
        });
        await CanalStore.instance.select(_canalA);

        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();

        expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {
          'ep-antigo',
        });
      },
    );

    test(
      'um canal diferente do que tinha o dado legado NUNCA herda esse dado',
      () async {
        await seed({
          'removed_downloaded_episode_ids': ['ep-antigo-da-tv-sim'],
        });
        await CanalStore.instance.select(_canalA);
        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();

        await CanalStore.instance.select(_canalB);
        expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), isEmpty);
      },
    );

    test(
      'sem canal no boot, o legado permanece no namespace primário e resolve ao selecionar',
      () async {
        await seed({
          'removed_downloaded_episode_ids': ['ep-antigo'],
        });

        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();

        await CanalStore.instance.select(_canalA);
        expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {
          'ep-antigo',
        });

        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();
        expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {
          'ep-antigo',
        });
      },
    );

    test(
      'só migra uma vez — não sobrescreve remoção nova do canal numa 2ª chamada',
      () async {
        await seed({
          'removed_downloaded_episode_ids': ['ep-antigo'],
        });
        await CanalStore.instance.select(_canalA);
        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();
        await DownloadsStorage.instance.removeEpisode('ep-novo');

        await DownloadsStorage.instance.migrateLegacyDataIfNeeded();

        expect(await DownloadsStorage.instance.getRemovedEpisodeIds(), {
          'ep-antigo',
          'ep-novo',
        });
      },
    );
  });
}
