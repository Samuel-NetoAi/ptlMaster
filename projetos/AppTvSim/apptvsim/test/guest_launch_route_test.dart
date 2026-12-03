import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/onboarding/presentation/pages/splash_page.dart';
import 'package:flutter_test/flutter_test.dart';

const _tvSim = Canal(
  id: 'tv-sim',
  slug: 'tv-sim-brasil',
  name: 'TV Sim Brasil',
  logoUrl: 'asset:tv.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 1,
);

const _partner = Canal(
  id: 'partner',
  slug: 'str6aming',
  name: 'STR6AMING',
  logoUrl: 'asset:partner.png',
  headerLogoUrl: null,
  color: '#C03AF3',
  tagline: null,
  displayOrder: 2,
);

void main() {
  test('retomada de parceiro visitante continua exigindo login', () {
    expect(guestLaunchRouteFor(_partner), '/login');
  });

  test('retomada da TV Sim Brasil visitante continua no login', () {
    expect(guestLaunchRouteFor(_tvSim), '/login');
  });

  test('visitante sem canal salvo abre o launcher', () {
    expect(guestLaunchRouteFor(null), '/welcome');
  });
}
