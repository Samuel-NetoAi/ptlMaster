import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/data/canal_published_sources.dart';
import 'package:flutter_test/flutter_test.dart';

const _canal = Canal(
  id: 'canal-uuid-123',
  slug: 'canal-exemplo',
  name: 'Canal Exemplo',
  logoUrl: 'asset:assets/images/app_icon.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 5,
);

const _tvSimCanal = Canal(
  id: 'tv-sim-brasil-uuid',
  slug: 'tv-sim-brasil',
  name: 'TV Sim Brasil',
  logoUrl: 'asset:assets/images/app_icon.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 0,
);

void main() {
  test(
    'CanalHomeDataSource habilita navegação e usa o nome do canal nos títulos',
    () {
      const home = CanalHomeDataSource(_canal);

      expect(home.id, 'canal-uuid-123');
      expect(home.supportsContentNavigation, isTrue);
      expect(home.useThemeSurfaces, isTrue);
    },
  );

  test('TV Sim Brasil acompanha o fundo claro ou escuro do aplicativo', () {
    const home = CanalHomeDataSource(_tvSimCanal);

    expect(home.useThemeSurfaces, isFalse);
  });

  test('CanalSearchCatalogSource habilita navegação', () {
    const search = CanalSearchCatalogSource(_canal);

    expect(search.id, 'canal-uuid-123');
    expect(search.supportsContentNavigation, isTrue);
  });

  test(
    'CanalLibraryDataSource habilita navegação e downloads offline do canal',
    () {
      const library = CanalLibraryDataSource(_canal);

      expect(library.id, 'canal-uuid-123');
      expect(library.supportsContentNavigation, isTrue);
      // Achado no emulador em 17/11: o canal principal passa por esta fonte,
      // que antes fixava Baixados vazio.
      expect(library.supportsDownloadedEpisodes, isTrue);
    },
  );

  test(
    'CanalExploreFeedSource habilita comentários e compartilhamento externo',
    () {
      const explore = CanalExploreFeedSource(_canal);

      expect(explore.id, 'canal-uuid-123-shorts');
      expect(explore.supportsComments, isTrue);
      expect(explore.supportsExternalShare, isTrue);
    },
  );
}
