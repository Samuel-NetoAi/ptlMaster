import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/app/widgets/channel_category_tabs.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/home/presentation/widgets/app_top_bar.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _GoldenUserSettingsController extends UserSettingsController {
  @override
  Future<UserSettings> build() async => const UserSettings(
    id: 'golden-user',
    name: 'Ana Sim',
    email: 'ana@example.com',
    subscriptionStatus: 'active',
    preferredLanguage: 'pt-BR',
    defaultQuality: 'auto',
    autoplayEnabled: true,
  );
}

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-VariableFont.ttf'));
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-VariableFont.ttf'));
    final comfortaa = FontLoader(
      'Comfortaa',
    )..addFont(rootBundle.load('assets/fonts/Comfortaa-VariableFont_wght.ttf'));
    await Future.wait([inter.load(), roboto.load(), comfortaa.load()]);
  });

  testWidgets('TV Sim Brasil — referência 375x812', (tester) async {
    await _pumpReference(
      tester,
      size: const Size(375, 812),
      appearance: ChannelAppearance.tvSimBrasil,
      channelName: 'TV Sim Brasil',
      heroTitle: 'TE CONTO UAI EP1',
      heroSubtitle: 'fofoca · 2026',
      shelfTitle: 'Exclusivos da TV Sim',
      logoFit: BoxFit.contain,
    );

    await expectLater(
      find.byKey(const ValueKey('channel-reference-home')),
      matchesGoldenFile('goldens/tv_sim_home_375x812.png'),
    );
  });

  testWidgets('GrupoRHSim — referência 393x852', (tester) async {
    const logoAsset = 'assets/images/partners/grupo_rhsim/header_logo.png';
    final appearance = ChannelThemeResolver.fromConfiguration(
      CanalThemeConfiguration(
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
      ),
      logoSource: logoAsset,
    );

    await _pumpReference(
      tester,
      size: const Size(393, 852),
      appearance: appearance,
      channelName: 'GrupoRHSim',
      heroTitle: 'Vozes da Cidade',
      heroSubtitle: 'Série documental · 2026 · 8 episódios',
      shelfTitle: 'Exclusivos GrupoRHSim',
      logoFit: BoxFit.contain,
    );

    await expectLater(
      find.byKey(const ValueKey('channel-reference-home')),
      matchesGoldenFile('goldens/grupo_rhsim_home_393x852.png'),
    );
  });

  testWidgets('STR6AMING — referência 393x852', (tester) async {
    const logoAsset = 'assets/images/partners/str6aming/launcher_icon.png';
    final appearance = ChannelThemeResolver.fromConfiguration(
      CanalThemeConfiguration(
        version: 1,
        source: 'manual',
        tokens: CanalThemeTokens(
          primary: '#39C6FF',
          secondary: '#FFFFFF',
          background: '#FFFFFF',
          surface: '#FFFFFF',
          textPrimary: '#17112A',
          textSecondary: '#686176',
          border: '#E0E0E0',
          onPrimary: _bestForegroundHex('#39C6FF'),
          indicator: '#39C6FF',
        ),
        layoutTemplate: 'tv-sim-brasil',
        layoutSchemaVersion: 1,
        homeOrder: const ['hero', 'exclusives', 'topTen', 'continueWatching'],
      ),
      logoSource: logoAsset,
      fontFamily: 'Comfortaa',
    );

    await _pumpReference(
      tester,
      size: const Size(393, 852),
      appearance: appearance,
      channelName: 'STR6AMING',
      heroTitle: 'Conexões que transformam',
      heroSubtitle: 'Histórias reais · 2026',
      shelfTitle: 'Exclusivos STR6AMING',
      logoFit: BoxFit.contain,
      useThemeSurfaces: true,
    );

    await expectLater(
      find.byKey(const ValueKey('channel-reference-home')),
      matchesGoldenFile('goldens/str6aming_roxo_home_393x852.png'),
    );
  });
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

Future<void> _pumpReference(
  WidgetTester tester, {
  required Size size,
  required ChannelAppearance appearance,
  required String channelName,
  required String heroTitle,
  required String heroSubtitle,
  required String shelfTitle,
  required BoxFit logoFit,
  bool useThemeSurfaces = false,
  bool? useThemeHeader,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userSettingsProvider.overrideWith(_GoldenUserSettingsController.new),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(appearance: appearance),
        home: RepaintBoundary(
          key: const ValueKey('channel-reference-home'),
          child: _ReferenceHome(
            channelName: channelName,
            heroTitle: heroTitle,
            heroSubtitle: heroSubtitle,
            shelfTitle: shelfTitle,
            logoFit: logoFit,
            useThemeSurfaces: useThemeSurfaces,
            useThemeHeader: useThemeHeader ?? false,
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => precacheImage(
      AssetImage(appearance.logoSource),
      tester.element(find.byKey(const ValueKey('channel-reference-home'))),
    ),
  );
  await tester.pumpAndSettle();
}

class _ReferenceHome extends StatelessWidget {
  const _ReferenceHome({
    required this.channelName,
    required this.heroTitle,
    required this.heroSubtitle,
    required this.shelfTitle,
    required this.logoFit,
    required this.useThemeSurfaces,
    required this.useThemeHeader,
  });

  final String channelName;
  final String heroTitle;
  final String heroSubtitle;
  final String shelfTitle;
  final BoxFit logoFit;
  final bool useThemeSurfaces;
  final bool useThemeHeader;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      extendBody: true,
      backgroundColor: useThemeSurfaces
          ? theme.scaffoldBackgroundColor
          : Colors.black,
      bottomNavigationBar: MotionBottomBar(
        selectedIndex: 0,
        onSelected: (_) {},
      ),
      body: Column(
        children: [
          AppTopBar(
            onDtvTap: () {},
            logoFit: logoFit,
            useThemeBackground: useThemeHeader,
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ChannelCategoryTabs(
                    items: const [
                      'Sugestões para Você',
                      'Séries de Comédia',
                      'Filmes',
                    ],
                    selectedIndex: 0,
                    onSelected: (_) {},
                  ),
                  ChannelHeroCarousel(
                    items: [
                      ChannelHeroItem(
                        id: channelName,
                        title: heroTitle,
                        subtitle: heroSubtitle,
                        rating: 'L',
                        badgeLabel: 'ORIGINAL',
                      ),
                    ],
                    imageBuilder: (_, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            theme.colorScheme.surface,
                            theme.colorScheme.primary.withValues(alpha: 0.72),
                            Colors.black,
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: ChannelLayoutTokens.sectionSpacing),
                  ChannelContentShelf(
                    title: shelfTitle,
                    height: 150,
                    itemCount: 3,
                    itemBuilder: (_, index) => ChannelPosterCard(
                      image: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              theme.colorScheme.primary.withValues(
                                alpha: 0.28 + (index * 0.12),
                              ),
                              theme.colorScheme.surface,
                            ],
                          ),
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: theme.colorScheme.onSurface,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 90),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
