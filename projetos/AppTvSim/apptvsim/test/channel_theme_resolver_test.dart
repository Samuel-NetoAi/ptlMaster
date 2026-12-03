import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_palette_generator.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TV Sim consome todos os tokens da versão publicada', () {
    final canal = _canalWithTheme(slug: 'tv-sim-brasil');

    final appearance = ChannelThemeResolver.resolve(canal);
    final theme = AppTheme.dark(appearance: appearance);

    expect(appearance.logoSource, 'assets/images/app_icon-removebg.png');
    expect(appearance.primary, const Color(0xFF17C984));
    expect(appearance.indicator, const Color(0xFF20D090));
    expect(theme.scaffoldBackgroundColor, const Color(0xFF090B0A));
    expect(theme.colorScheme.surface, const Color(0xFF101713));
  });

  test('TV Sim sem logo de header usa a marca horizontal canônica', () {
    final canal = Canal.fromJson({
      ..._baseJson,
      'logo_url': 'asset:assets/images/app_icon.png',
      'header_logo_url': null,
      'theme': _themeJson,
    });

    final appearance = ChannelThemeResolver.resolve(canal);

    expect(appearance.logoSource, 'assets/images/app_icon-removebg.png');
  });

  test(
    'STR6AMING e GrupoRHSim usam o tema publicado, sem override por slug',
    () {
      // Os dois já têm CanalThemeVersion publicado com cor própria (teal
      // #18C98B / azul #39C6FF) — o resolver não pode mais forçar uma
      // paleta preto-e-branco hardcoded por slug (ver
      // channel_theme_resolver.dart, removido em 2026-08-11): isso escondia
      // o tema real já publicado no banco pra esses dois canais.
      for (final slug in ['str6aming', 'grupo-rhsim']) {
        final appearance = ChannelThemeResolver.resolve(
          _canalWithTheme(slug: slug, primary: '#39C6FF', secondary: '#FFFFFF'),
        );

        expect(appearance.primary, const Color(0xFF39C6FF));
        expect(appearance.background, isNot(Colors.black));
        expect(appearance.onPrimary, Colors.black);
        expect(appearance.indicator, const Color(0xFF20D090));
      }
    },
  );

  test('token hexadecimal inválido recebe fallback isolado', () {
    final canal = _canalWithTheme(
      slug: 'novo-canal',
      primary: 'verde',
      secondary: '#C026D3',
    );

    final appearance = ChannelThemeResolver.resolve(canal);

    expect(appearance.primary, ChannelAppearance.tvSimPrimary);
    expect(appearance.secondary, const Color(0xFFC026D3));
    expect(appearance.logoSource, 'assets/images/app_icon-removebg.png');
  });

  test('configuração estrutural corrompida é ignorada com segurança', () {
    final canal = Canal.fromJson({
      ..._baseJson,
      'theme': {
        ..._themeJson,
        'layout': {
          'template': 'layout-inventado',
          'schema_version': 1,
          'home_order': ['hero'],
        },
      },
    });

    expect(canal.theme, isNull);
    final appearance = ChannelThemeResolver.resolve(canal);
    expect(appearance.primary, ChannelAppearance.tvSimBrasil.primary);
    expect(appearance.background, ChannelAppearance.tvSimBrasil.background);
    expect(appearance.logoSource, 'assets/images/app_icon-removebg.png');
  });

  test(
    'tenant arbitrário usa o mesmo resolvedor e mantém contraste seguro',
    () {
      final appearance = ChannelThemeResolver.resolve(
        _canalWithTheme(slug: 'canal-sem-widget-proprio'),
      );

      expect(
        ChannelPaletteGenerator.contrastRatio(
          appearance.primary,
          appearance.background,
        ),
        greaterThanOrEqualTo(3),
      );
      expect(
        ChannelPaletteGenerator.contrastRatio(
          appearance.onPrimary,
          appearance.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    },
  );

  test(
    'canal publicado com tema real é resolvido para o contrato final TV Sim',
    () {
      const configuration = CanalThemeConfiguration(
        version: 7,
        source: 'manual',
        tokens: CanalThemeTokens(
          primary: '#18C98B',
          secondary: '#FFFFFF',
          background: '#FFFFFF',
          surface: '#FFFFFF',
          textPrimary: '#102019',
          textSecondary: '#52665D',
          border: '#E0E0E0',
          onPrimary: '#000000',
          indicator: '#18C98B',
        ),
        layoutTemplate: 'tv-sim-brasil',
        layoutSchemaVersion: 1,
        homeOrder: ['hero', 'exclusives', 'topTen', 'continueWatching'],
      );
      final appearance = ChannelThemeResolver.fromConfiguration(
        configuration,
        logoSource: 'assets/images/partners/grupo_rhsim/header_logo.png',
      );

      expect(configuration.layoutTemplate, 'tv-sim-brasil');
      expect(configuration.homeOrder, const [
        'hero',
        'exclusives',
        'topTen',
        'continueWatching',
      ]);
      expect(appearance.primary, const Color(0xFF18C98B));
      expect(appearance.onPrimary, Colors.black);
    },
  );
}

const _baseJson = <String, dynamic>{
  'id': 'canal-id',
  'slug': 'tv-sim-brasil',
  'name': 'Canal',
  'logo_url': 'asset:assets/branding/app_icon.png',
  'header_logo_url': 'asset:assets/images/app_icon-removebg.png',
  'color': '#17C984',
  'tagline': null,
  'display_order': 1,
};

const _themeJson = <String, dynamic>{
  'version': 4,
  'source': 'manual',
  'tokens': {
    'primary': '#17C984',
    'secondary': '#3FD89B',
    'background': '#090B0A',
    'surface': '#101713',
    'text_primary': '#FFFFFF',
    'text_secondary': '#A8B0AC',
    'border': '#2A332F',
    'on_primary': '#000000',
    'indicator': '#20D090',
  },
  'layout': {
    'template': 'tv-sim-brasil',
    'schema_version': 1,
    'home_order': ['hero', 'exclusives', 'topTen', 'continueWatching'],
  },
};

Canal _canalWithTheme({
  required String slug,
  String primary = '#17C984',
  String secondary = '#3FD89B',
}) {
  final tokens =
      Map<String, dynamic>.from(_themeJson['tokens']! as Map<String, dynamic>)
        ..['primary'] = primary
        ..['secondary'] = secondary;
  return Canal.fromJson({
    ..._baseJson,
    'slug': slug,
    'theme': {..._themeJson, 'tokens': tokens},
  });
}
