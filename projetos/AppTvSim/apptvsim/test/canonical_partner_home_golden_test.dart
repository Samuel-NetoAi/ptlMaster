import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/app/theme/partner_theme_engine.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_tag.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/home_tab.dart';
import 'package:apptvsim/features/home/presentation/sources/home_data_source.dart';
import 'package:apptvsim/features/home/presentation/widgets/app_top_bar.dart';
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

/// Fonte estática usada só pra golden — mesma ideia da antiga
/// `PartnerHomeDataSource` (dado fixo, sem rede), agora parametrizada por
/// [Canal] em vez de `PartnerExperience`.
class _GoldenHomeDataSource implements HomeDataSource {
  _GoldenHomeDataSource(this.canal) : id = canal.slug;

  final Canal canal;

  @override
  final String id;

  @override
  bool get supportsContentNavigation => false;

  @override
  bool get useThemeSurfaces => false;

  @override
  HomeSections watch(WidgetRef ref) {
    final cards = List.generate(
      4,
      (index) => ContentCard(
        id: '${canal.slug}-card-$index',
        title: 'Título ${index + 1}',
        type: index.isEven ? 'movie' : 'series',
        thumbnailUrl: 'asset:assets/images/partners/aurora/poster-rhythm.webp',
        releaseYear: 2026,
        isPremium: index == 0,
      ),
    );

    return HomeSections(
      categories: const AsyncData([
        ContentTag(id: 'inicio', label: 'Início', slug: 'inicio'),
      ]),
      hero: AsyncData([
        HomeHeroEntry(
          item: ChannelHeroItem(
            id: '${canal.slug}-hero',
            title: 'Conteúdo exclusivo',
            subtitle: '${canal.name} · 2026',
            rating: 'L',
            badgeLabel: 'EXCLUSIVO',
            primaryActionLabel: 'Assistir agora',
          ),
          imageSource:
              'asset:assets/images/partners/aurora/poster-mangrove.webp',
        ),
      ]),
      exclusivesTitle: 'Exclusivos ${canal.name}',
      exclusives: AsyncData(cards),
      topTenTitle: 'Top 10 ${canal.name}',
      topTen: AsyncData(cards.reversed.toList(growable: false)),
      continueWatching: AsyncData([
        for (final entry in cards.take(2).indexed)
          ProgressEntry(
            contentId: entry.$2.id,
            title: entry.$2.title,
            thumbnailUrl: entry.$2.thumbnailUrl,
            progressPercent: const [0.42, 0.68][entry.$1],
            seasonNumber: 1,
            episodeNumber: entry.$1 + 1,
          ),
      ]),
      watchlist: const AsyncData([]),
      shelves: [
        HomeShelfData(
          title: 'Novidades ${canal.name}',
          data: AsyncData(cards),
          onlyWhenUnfiltered: true,
        ),
      ],
    );
  }

  @override
  Future<void> refresh(WidgetRef ref) async {}
}

const _grupoRhSimCanal = Canal(
  id: 'canal-grupo-rhsim',
  slug: 'grupo-rhsim',
  name: 'GrupoRHSim',
  logoUrl: 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
  headerLogoUrl: 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
  color: '#18C98B',
  tagline: 'Pessoas criam conexões',
  displayOrder: 2,
  theme: CanalThemeConfiguration(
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
      onPrimary: '#000000',
      indicator: '#18C98B',
    ),
    layoutTemplate: 'tv-sim-brasil',
    layoutSchemaVersion: 1,
    homeOrder: ['hero', 'exclusives', 'topTen', 'continueWatching'],
  ),
);

const _str6amingCanal = Canal(
  id: 'canal-str6aming',
  slug: 'str6aming',
  name: 'STR6AMING',
  logoUrl: 'asset:assets/images/partners/str6aming/launcher_icon.png',
  headerLogoUrl: 'asset:assets/images/partners/str6aming/launcher_icon.png',
  color: '#39C6FF',
  tagline: 'Jogue. Assista. Conecte.',
  displayOrder: 3,
  theme: CanalThemeConfiguration(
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
      onPrimary: '#000000',
      indicator: '#39C6FF',
    ),
    layoutTemplate: 'tv-sim-brasil',
    layoutSchemaVersion: 1,
    homeOrder: ['hero', 'exclusives', 'topTen', 'continueWatching'],
  ),
);

const _rosaStreamCanal = Canal(
  id: 'canal-rosa-stream',
  slug: 'rosa-stream',
  name: 'ROSA STREAM',
  logoUrl: 'asset:assets/images/partners/rosa_stream/header_logo.webp',
  headerLogoUrl: 'asset:assets/images/partners/rosa_stream/header_logo.webp',
  color: '#FF2F7D',
  tagline: 'Assista. Sinta. Compartilhe.',
  displayOrder: 4,
  theme: CanalThemeConfiguration(
    version: 1,
    source: 'manual',
    tokens: CanalThemeTokens(
      primary: '#FF2F7D',
      secondary: '#FFF1F7',
      background: '#FFFFFF',
      surface: '#FFFFFF',
      textPrimary: '#2B071B',
      textSecondary: '#725164',
      border: '#E0E0E0',
      onPrimary: '#FFFFFF',
      indicator: '#FF2F7D',
    ),
    layoutTemplate: 'tv-sim-brasil',
    layoutSchemaVersion: 1,
    homeOrder: ['hero', 'exclusives', 'topTen', 'continueWatching'],
  ),
);

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-VariableFont.ttf'));
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-VariableFont.ttf'));
    final comfortaa = FontLoader(
      'Comfortaa',
    )..addFont(rootBundle.load('assets/fonts/Comfortaa-VariableFont_wght.ttf'));
    final materialIcons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([
      inter.load(),
      roboto.load(),
      comfortaa.load(),
      materialIcons.load(),
    ]);
  });

  testWidgets('Home canônica GrupoRHSim — tema padrão', (tester) async {
    await _pumpHome(tester, _grupoRhSimCanal);

    await expectLater(
      find.byKey(const ValueKey('canonical-partner-home-golden')),
      matchesGoldenFile(
        'goldens/canonical_partner_grupo_rhsim_home_393x852.png',
      ),
    );
  });

  testWidgets('Home canônica STR6AMING — tema padrão', (tester) async {
    await _pumpHome(tester, _str6amingCanal);

    await expectLater(
      find.byKey(const ValueKey('canonical-partner-home-golden')),
      matchesGoldenFile('goldens/canonical_partner_str6aming_home_393x852.png'),
    );
  });

  testWidgets('Home canônica ROSA STREAM — tema rosa', (tester) async {
    await _pumpHome(tester, _rosaStreamCanal);

    await expectLater(
      find.byKey(const ValueKey('canonical-partner-home-golden')),
      matchesGoldenFile(
        'goldens/canonical_partner_rosa_stream_home_393x852.png',
      ),
    );
  });
}

Future<void> _pumpHome(WidgetTester tester, Canal canal) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final appearance = ChannelThemeResolver.resolve(canal);
  final theme = PartnerThemeEngine.build(
    AppTheme.dark(appearance: appearance),
    appearance,
  );
  final source = _GoldenHomeDataSource(canal);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userSettingsProvider.overrideWith(_GoldenUserSettingsController.new),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: RepaintBoundary(
          key: const ValueKey('canonical-partner-home-golden'),
          child: Scaffold(
            extendBody: true,
            backgroundColor: theme.scaffoldBackgroundColor,
            bottomNavigationBar: MotionBottomBar(
              selectedIndex: 0,
              onSelected: (_) {},
            ),
            body: Column(
              children: [
                AppTopBar(logoFit: BoxFit.contain, onDtvTap: () {}),
                Expanded(
                  child: HomeTab(
                    showTopBar: false,
                    dataSource: source,
                    onLibraryTap: () {},
                    onDtvTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  final imageContext = tester.element(
    find.byKey(const ValueKey('canonical-partner-home-golden')),
  );
  await tester.runAsync(
    () => Future.wait([
      for (final path in const [
        'assets/images/partners/aurora/poster-rhythm.webp',
        'assets/images/partners/aurora/poster-mangrove.webp',
        'assets/images/partners/aurora/poster-kitchen.webp',
        'assets/images/partners/aurora/poster-observatory.webp',
      ])
        precacheImage(AssetImage(path), imageContext),
    ]),
  );
  await tester.pump(const Duration(milliseconds: 2200));
}
