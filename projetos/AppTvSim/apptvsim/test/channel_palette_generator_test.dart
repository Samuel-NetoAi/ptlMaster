import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_palette_generator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ignora transparência, preto, branco e cinza', () {
    final palette = ChannelPaletteGenerator.fromRgba(const [
      255, 0, 0, 0, // vermelho transparente
      0, 0, 0, 255, // preto
      255, 255, 255, 255, // branco
      128, 128, 128, 255, // cinza
      24, 201, 139, 255, // verde da marca
      24, 201, 139, 255,
    ], fallbackColor: const Color(0xFF0055AA));

    expect(palette.usedFallback, isFalse);
    expect(palette.representative, const Color(0xFF18C98B));
    expect(HSLColor.fromColor(palette.primary).hue, closeTo(159, 3));
  });

  test('usa canal.color quando a logo não possui cor útil', () {
    const fallback = Color(0xFF7C3AED);
    final palette = ChannelPaletteGenerator.fromRgba(const [
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      255,
      255,
      255,
      255,
      255,
      160,
      160,
      160,
      255,
    ], fallbackColor: fallback);

    expect(palette.usedFallback, isTrue);
    expect(palette.representative, fallback);
    expect(
      ChannelPaletteGenerator.contrastRatio(
        palette.primary,
        palette.background,
      ),
      greaterThanOrEqualTo(3),
    );
    expect(
      ChannelPaletteGenerator.contrastRatio(
        palette.textPrimary,
        palette.background,
      ),
      greaterThanOrEqualTo(7),
    );
    expect(
      ChannelPaletteGenerator.contrastRatio(palette.onPrimary, palette.primary),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('prioriza a família de cor com maior presença', () {
    final pixels = <int>[
      for (var index = 0; index < 8; index++) ...[20, 90, 220, 255],
      for (var index = 0; index < 3; index++) ...[240, 110, 20, 255],
    ];
    final palette = ChannelPaletteGenerator.fromRgba(
      pixels,
      fallbackColor: const Color(0xFF17C984),
    );

    final representative = palette.representative;
    expect(representative.b, greaterThan(representative.r));
    expect(representative.b, greaterThan(representative.g));
  });

  test('gera tokens hexadecimais aceitos por ChannelAppearance', () {
    final palette = ChannelPaletteGenerator.fromRgba(const [
      24,
      201,
      139,
      255,
    ], fallbackColor: const Color(0xFF17C984));
    final tokens = palette.toThemeHex();
    final appearance = ChannelAppearance.fromGeneratedPalette(
      logoSource: 'assets/logo.png',
      palette: palette,
    );

    expect(tokens.keys, containsAll(const ['indicator', 'onPrimary']));
    expect(tokens.values, everyElement(matches(RegExp(r'^#[0-9A-F]{6}$'))));
    expect(appearance.primary, palette.primary);
    expect(appearance.background, palette.background);
    expect(appearance.onPrimary, palette.onPrimary);
    expect(appearance.logoSource, 'assets/logo.png');
  });

  test('rejeita sequência RGBA incompleta', () {
    expect(
      () => ChannelPaletteGenerator.fromRgba(const [
        10,
        20,
        30,
      ], fallbackColor: const Color(0xFF17C984)),
      throwsArgumentError,
    );
  });

  testWidgets('extrai cores das logos reais dos dois canais', (tester) async {
    late ChannelGeneratedPalette tvSim;
    late ChannelGeneratedPalette grupoRhSim;
    await tester.runAsync(() async {
      tvSim = await ChannelPaletteGenerator.fromAsset(
        bundle: rootBundle,
        asset: 'assets/images/app_icon-removebg.png',
        fallbackColor: const Color(0xFF17C984),
      );
      grupoRhSim = await ChannelPaletteGenerator.fromAsset(
        bundle: rootBundle,
        asset: 'assets/images/partners/grupo_rhsim/launcher_icon.png',
        fallbackColor: const Color(0xFF18C98B),
      );
    });

    expect(tvSim.usedFallback, isFalse);
    expect(grupoRhSim.usedFallback, isFalse);
    expect(
      HSLColor.fromColor(tvSim.representative).saturation,
      greaterThan(0.3),
    );
    expect(
      HSLColor.fromColor(grupoRhSim.representative).saturation,
      greaterThan(0.3),
    );
  });

  testWidgets('asset inválido volta com segurança para canal.color', (
    tester,
  ) async {
    const fallback = Color(0xFF0EA5E9);
    late ChannelGeneratedPalette palette;
    await tester.runAsync(() async {
      palette = await ChannelPaletteGenerator.fromAsset(
        bundle: rootBundle,
        asset: 'assets/images/inexistente.png',
        fallbackColor: fallback,
      );
    });

    expect(palette.usedFallback, isTrue);
    expect(palette.representative, fallback);
  });
}
