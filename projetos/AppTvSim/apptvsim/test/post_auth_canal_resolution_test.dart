import 'package:apptvsim/app/services/post_auth_navigation.dart';
import 'package:apptvsim/features/auth/data/launcher_profile_store.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _grupoRhSimCanal = Canal(
  id: 'canal-grupo-rhsim',
  slug: 'grupo-rhsim',
  name: 'GrupoRHSim',
  logoUrl: 'asset:grupo.png',
  headerLogoUrl: null,
  color: '#18C98B',
  tagline: null,
  displayOrder: 2,
);

const _tvSimCanal = Canal(
  id: 'canal-tv-sim',
  slug: 'tv-sim-brasil',
  name: 'TV Sim Brasil',
  logoUrl: 'asset:tvsim.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 1,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CanalStore.instance.clear();
    // Nome já capturado — sem isso, resolveAuthenticatedLaunchTarget sempre
    // devolve firstAccess, independente do canal selecionado.
    await LauncherProfileStore.instance.saveDisplayName('Fulano de Tal');
  });

  test('canal-parceiro desativado não é restaurado na entrada', () async {
    await CanalStore.instance.select(_grupoRhSimCanal);

    final resolution = await resolveAuthenticatedLaunchTarget();

    expect(resolution.target, AuthenticatedLaunchTarget.mainShell);
    expect(resolution.canal, isNull);
  });

  test('TV Sim Brasil selecionada resolve pra mainShell com o Canal explícito, '
      'igual a qualquer outro canal — "canais como objetos" não tem mais caso '
      'especial por slug', () async {
    await CanalStore.instance.select(_tvSimCanal);

    final resolution = await resolveAuthenticatedLaunchTarget();

    expect(resolution.target, AuthenticatedLaunchTarget.mainShell);
    expect(resolution.canal, _tvSimCanal);
  });

  test(
    'sem canal selecionado entra na TV Sim sem abrir launcher desativado',
    () async {
      final resolution = await resolveAuthenticatedLaunchTarget();

      expect(resolution.target, AuthenticatedLaunchTarget.mainShell);
      expect(resolution.canal, isNull);
    },
  );
}
