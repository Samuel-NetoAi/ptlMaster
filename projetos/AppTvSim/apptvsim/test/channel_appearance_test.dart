import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/app/theme/partner_theme_engine.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Tema de exemplo (GrupoRHSim) usado pra exercitar a resolução de tema com um
// CanalThemeConfiguration real — mesmo contrato que o painel admin publica
// pra qualquer canal, sem depender de nenhum JSON hardcoded por marca.
const _grupoRhSimLogoAsset =
    'assets/images/partners/grupo_rhsim/header_logo.png';
final _grupoRhSimTheme = CanalThemeConfiguration(
  version: 1,
  source: 'manual',
  tokens: CanalThemeTokens(
    primary: '#18C98B',
    secondary: '#FFFFFF',
    background: '#FFFFFF',
    surface: '#FFFFFF',
    textPrimary: '#102019',
    textSecondary: '#52665D',
    border: '#E0E0E0',
    onPrimary: _bestForegroundHex('#18C98B'),
    indicator: '#18C98B',
  ),
  layoutTemplate: 'tv-sim-brasil',
  layoutSchemaVersion: 1,
  homeOrder: const ['hero', 'exclusives', 'topTen', 'continueWatching'],
);

void main() {
  test('configuração inválida recebe fallback token por token', () {
    final appearance = ChannelAppearance.fromHex(
      logoSource: '',
      primary: '#18C98B',
      secondary: 'verde',
      background: null,
      surface: '#101713',
      textPrimary: '#FFFFFF',
      textSecondary: '#AAB8B1',
      border: '#26352E',
    );

    expect(appearance.logoSource, ChannelAppearance.tvSimBrasil.logoSource);
    expect(appearance.primary, const Color(0xFF18C98B));
    expect(appearance.secondary, ChannelAppearance.tvSimBrasil.secondary);
    expect(appearance.background, ChannelAppearance.tvSimBrasil.background);
    expect(appearance.surface, const Color(0xFF101713));
  });

  test('tema principal expõe a identidade canônica da TV Sim Brasil', () {
    final theme = AppTheme.dark();
    final appearance = theme.extension<ChannelAppearance>();

    expect(appearance, isNotNull);
    expect(appearance!.logoSource, 'assets/images/app_icon-removebg.png');
    expect(theme.colorScheme.primary, appearance.primary);
    expect(theme.scaffoldBackgroundColor, appearance.background);
    expect(theme.scaffoldBackgroundColor, Colors.black);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Roboto');
    expect(ChannelLayoutTokens.heroAspectRatio, 0.73);
    expect(ChannelLayoutTokens.heroViewportFraction, 1);
    expect(ChannelLayoutTokens.heroCardRadius, 0);
    expect(ChannelLayoutTokens.carouselCardRadius, 8);
  });

  testWidgets(
    'token de superfície da bottom bar acompanha a cor real da pílula',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark(), home: const Placeholder()),
      );
      final context = tester.element(find.byType(Placeholder));

      expect(
        ChannelLayoutTokens.bottomBarSurface,
        MotionBottomBar.basePillColor(context),
      );
    },
  );

  test(
    'borda dos cards herda o tom do fundo do canal via colorScheme.outline',
    () {
      final theme = AppTheme.dark();
      final appearance = theme.extension<ChannelAppearance>()!;

      expect(theme.colorScheme.outline, appearance.border);
    },
  );

  test('tema do canal substitui só a identidade e mantém a estrutura', () {
    final appearance = ChannelThemeResolver.fromConfiguration(
      _grupoRhSimTheme,
      logoSource: _grupoRhSimLogoAsset,
    );
    final theme = PartnerThemeEngine.build(AppTheme.dark(), appearance);
    final resolvedAppearance = theme.extension<ChannelAppearance>();
    final partnerValues = theme.extension<PartnerThemeValues>();

    expect(resolvedAppearance, isNotNull);
    expect(resolvedAppearance!.logoSource, _grupoRhSimLogoAsset);
    expect(resolvedAppearance.primary, const Color(0xFF18C98B));
    expect(theme.colorScheme.primary, resolvedAppearance.primary);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Roboto');
    expect(_grupoRhSimTheme.layoutTemplate, 'tv-sim-brasil');
    expect(partnerValues!.radius, ChannelLayoutTokens.cardRadius);
  });

  test('identidade com fundo claro mantém ícones e botões legíveis', () {
    final appearance = ChannelThemeResolver.fromConfiguration(
      _grupoRhSimTheme,
      logoSource: _grupoRhSimLogoAsset,
    );
    final theme = PartnerThemeEngine.build(AppTheme.dark(), appearance);
    final states = <WidgetState>{};

    expect(theme.brightness, Brightness.light);
    expect(theme.iconTheme.color, appearance.textPrimary);
    expect(
      theme.iconButtonTheme.style!.foregroundColor!.resolve(states),
      appearance.textPrimary,
    );
    expect(
      theme.outlinedButtonTheme.style!.foregroundColor!.resolve(states),
      appearance.textPrimary,
    );
    expect(
      theme.filledButtonTheme.style!.foregroundColor!.resolve(states),
      appearance.onPrimary,
    );
    expect(
      _contrast(appearance.surface, appearance.textPrimary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrast(appearance.primary, appearance.onPrimary),
      greaterThanOrEqualTo(4.5),
    );
  });
}

double _contrast(Color first, Color second) {
  final lighter = first.computeLuminance() > second.computeLuminance()
      ? first
      : second;
  final darker = lighter == first ? second : first;
  return (lighter.computeLuminance() + 0.05) /
      (darker.computeLuminance() + 0.05);
}

// Mesma lógica que o antigo PartnerChannelThemeAdapter usava pra escolher
// preto/branco por contraste — preservada aqui só pro fixture do teste.
String _bestForegroundHex(String backgroundHex) {
  final background = Color(
    int.parse('FF${backgroundHex.substring(1)}', radix: 16),
  );
  final blackRatio = (background.computeLuminance() + 0.05) / 0.05;
  final whiteRatio = 1.05 / (background.computeLuminance() + 0.05);
  return blackRatio >= whiteRatio ? '#000000' : '#FFFFFF';
}
