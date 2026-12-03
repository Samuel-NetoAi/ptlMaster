import 'package:apptvsim/features/account/presentation/widgets/profile_banner.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/app/theme/partner_theme_engine.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/features/account/presentation/pages/account_settings_page.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/domain/live_schedule.dart';
import 'package:apptvsim/features/home/domain/search_catalog_source.dart';
import 'package:apptvsim/features/home/presentation/pages/live_tab.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:apptvsim/features/home/presentation/providers/live_schedule_providers.dart';
import 'package:apptvsim/features/home/presentation/sources/library_data_source.dart';
import 'package:apptvsim/features/home/presentation/widgets/app_top_bar.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:apptvsim/features/shorts/data/models/short_video.dart';
import 'package:apptvsim/features/shorts/domain/explore_feed_source.dart';
import 'package:apptvsim/features/shorts/presentation/pages/explore_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_schedule_fixture.dart';

enum _GoldenSurface { live, explore, search, profile }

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
    final materialIcons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([
      inter.load(),
      roboto.load(),
      comfortaa.load(),
      materialIcons.load(),
    ]);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ProfileBannerMedia.enableVideo = false;
  });

  for (final channelId in const [
    'tv_sim',
    'grupo_rhsim',
    'str6aming',
    'rosa_stream',
  ]) {
    for (final surface in _GoldenSurface.values) {
      testWidgets('$channelId — ${surface.name} canônico 393x852', (
        tester,
      ) async {
        final channel = _channel(channelId);
        await _pumpSurface(tester, channel, surface);

        await expectLater(
          find.byKey(const ValueKey('canonical-channel-page-golden')),
          matchesGoldenFile(
            'goldens/canonical_${channel.id}_${surface.name}_393x852.png',
          ),
        );
      });
    }
  }
}

class _GoldenChannel {
  const _GoldenChannel({
    required this.id,
    required this.theme,
    required this.logoAsset,
    required this.partner,
    required this.liveSchedule,
    required this.exploreSource,
    required this.searchSource,
    required this.librarySource,
  });

  final String id;
  final ThemeData theme;
  final String logoAsset;
  final bool partner;
  final LiveSchedule liveSchedule;
  final ExploreFeedSource exploreSource;
  final SearchCatalogSource searchSource;
  final LibraryDataSource librarySource;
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

_GoldenChannel _channel(String id) {
  if (id == 'tv_sim') {
    const appearance = ChannelAppearance.tvSimBrasil;
    final cards = _tvCards;
    return _GoldenChannel(
      id: id,
      theme: AppTheme.dark(appearance: appearance),
      logoAsset: appearance.logoSource,
      partner: false,
      liveSchedule: liveScheduleFixture(),
      exploreSource: _StaticExploreSource('tv-sim-golden', cards),
      searchSource: _StaticSearchSource('tv-sim-golden', cards),
      librarySource: _StaticLibrarySource('tv-sim-golden', cards),
    );
  }

  final canal = switch (id) {
    'grupo_rhsim' => _grupoRhSimCanal,
    'rosa_stream' => _rosaStreamCanal,
    _ => _str6amingCanal,
  };
  final appearance = ChannelThemeResolver.resolve(canal);
  final theme = PartnerThemeEngine.build(
    AppTheme.dark(appearance: appearance),
    appearance,
  );
  final cards = _tvCards;

  return _GoldenChannel(
    id: id,
    theme: theme,
    logoAsset: appearance.logoSource,
    partner: true,
    liveSchedule: liveScheduleFixture(),
    exploreSource: _StaticExploreSource('$id-golden', cards),
    searchSource: _StaticSearchSource('$id-golden', cards),
    librarySource: _StaticLibrarySource('$id-golden', cards),
  );
}

Future<void> _pumpSurface(
  WidgetTester tester,
  _GoldenChannel channel,
  _GoldenSurface surface,
) async {
  // Publicações pertence ao Perfil; não consultar a API real no golden.
  ApiClient.init();
  ApiClient.instance.dio.interceptors.clear();
  ApiClient.instance.dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final isShorts = options.path.endsWith('/shorts');
        handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: isShorts
                ? {
                    'data': <dynamic>[],
                    'meta': {'next_cursor': null},
                  }
                : {
                    'data': {
                      'id': 'golden-user',
                      'name': 'Ana Sim',
                      'followers_count': 0,
                      'shorts_count': 0,
                      'is_self': true,
                      'is_following': false,
                    },
                  },
          ),
        );
      },
    ),
  );
  FocusManager.instance.primaryFocus?.unfocus();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final selectedIndex = switch (surface) {
    _GoldenSurface.live => 1,
    _GoldenSurface.explore => 2,
    _GoldenSurface.search => null,
    _GoldenSurface.profile => 3,
  };
  final content = switch (surface) {
    _GoldenSurface.live => LiveTab(
      active: true,
      showTopBar: false,
      onDtvTap: () {},
      scheduleScope: channel.id,
      clock: () => DateTime(2026, 8, 6, 15, 20),
    ),
    _GoldenSurface.explore => ExploreTab(
      active: true,
      feedSource: channel.exploreSource,
      onLinhaTap: () {},
      onComunidadeTap: () {},
    ),
    _GoldenSurface.search => SearchPage(
      autofocus: false,
      showTopBar: false,
      onDtvTap: () {},
      catalogSource: channel.searchSource,
    ),
    _GoldenSurface.profile => ProfileTab(
      libraryDataSource: channel.librarySource,
      onDtvTap: () {},
    ),
  };
  final body =
      surface == _GoldenSurface.explore || surface == _GoldenSurface.profile
      ? content
      : Column(
          children: [
            AppTopBar(logoFit: BoxFit.contain, onDtvTap: () {}),
            Expanded(child: content),
          ],
        );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userSettingsProvider.overrideWith(_GoldenUserSettingsController.new),
        liveScheduleSourceProvider.overrideWithValue(
          StaticLiveScheduleSource(channel.liveSchedule),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: channel.theme,
        home: RepaintBoundary(
          key: const ValueKey('canonical-channel-page-golden'),
          child: Scaffold(
            extendBody: true,
            backgroundColor: channel.theme.scaffoldBackgroundColor,
            body: body,
            bottomNavigationBar: selectedIndex == null
                ? null
                : MotionBottomBar(
                    selectedIndex: selectedIndex,
                    onSelected: (_) {},
                  ),
          ),
        ),
      ),
    ),
  );

  if (surface == _GoldenSurface.profile) {
    await tester.pumpAndSettle();
    expect(
      find.text('Não foi possível carregar este perfil de publicações.'),
      findsNothing,
    );
    expect(find.text('Ana Sim'), findsWidgets);
  }

  final imageContext = tester.element(
    find.byKey(const ValueKey('canonical-channel-page-golden')),
  );
  final assets = <String>{
    channel.logoAsset,
    'assets/images/partners/aurora/poster-rhythm.webp',
    'assets/images/partners/aurora/poster-mangrove.webp',
    'assets/images/partners/aurora/poster-kitchen.webp',
    'assets/images/partners/aurora/poster-observatory.webp',
    ProfileBannerStyle.ondasVerdes.poster,
  };
  await tester.runAsync(
    () => Future.wait([
      for (final asset in assets)
        precacheImage(
          AssetImage(asset.startsWith('asset:') ? asset.substring(6) : asset),
          imageContext,
        ),
    ]),
  );
  // Resolve providers assíncronos e conclui as animações da superfície.
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump(const Duration(milliseconds: 1000));
}

const _tvCards = <ContentCard>[
  ContentCard(
    id: 'tv-sim-jerusa',
    title: 'Jerusa Defende',
    type: 'series',
    thumbnailUrl: 'asset:assets/images/partners/aurora/poster-rhythm.webp',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Drama'],
  ),
  ContentCard(
    id: 'tv-sim-origem',
    title: 'Origem',
    type: 'movie',
    thumbnailUrl: 'asset:assets/images/partners/aurora/poster-mangrove.webp',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Aventura'],
  ),
  ContentCard(
    id: 'tv-sim-conexoes',
    title: 'Conexões do Brasil',
    type: 'doc',
    thumbnailUrl: 'asset:assets/images/partners/aurora/poster-kitchen.webp',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Documentário'],
  ),
  ContentCard(
    id: 'tv-sim-futuro',
    title: 'Futuro Agora',
    type: 'series',
    thumbnailUrl: 'asset:assets/images/partners/aurora/poster-observatory.webp',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Tecnologia'],
  ),
];

class _StaticSearchSource implements SearchCatalogSource {
  const _StaticSearchSource(this.id, this.cards);

  @override
  final String id;
  final List<ContentCard> cards;

  @override
  bool get supportsContentNavigation => false;

  @override
  Future<List<ContentCard>> getPopular() async => cards.reversed.toList();
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => cards.take(3).toList();

  @override
  Future<List<ContentCard>> getSuggestions() async => cards;

  @override
  Future<List<ContentCard>> search(String query) async => cards;
}

class _StaticLibrarySource implements LibraryDataSource {
  _StaticLibrarySource(this.id, List<ContentCard> cards)
    : _sections = LibrarySections(
        favorites: AsyncData([
          for (final card in cards.take(3))
            WatchlistEntry(
              id: 'favorite-${card.id}',
              contentId: card.id,
              addedAt: DateTime(2026, 8, 6),
              content: card,
            ),
        ]),
        downloads: const AsyncData([]),
        continueWatching: AsyncData([
          for (final entry in cards.take(2).indexed)
            ProgressEntry(
              contentId: entry.$2.id,
              title: entry.$2.title,
              thumbnailUrl: entry.$2.thumbnailUrl,
              progressPercent: const [0.64, 0.31][entry.$1],
              seasonNumber: 1,
              episodeNumber: entry.$1 + 1,
            ),
        ]),
      );

  @override
  final String id;
  final LibrarySections _sections;

  @override
  bool get supportsContentNavigation => false;

  @override
  bool get supportsDownloadedEpisodes => false;

  @override
  LibrarySections watch(WidgetRef ref) => _sections;
}

class _StaticExploreSource implements ExploreFeedSource {
  _StaticExploreSource(this.id, List<ContentCard> cards)
    : _items = [
        for (final card in cards)
          ShortVideo(
            id: 'short-${card.id}',
            title: card.title,
            synopsis: 'Histórias que conectam pessoas em todo o Brasil.',
            creator: 'tvsimbrasil',
            hashtags: const ['tvsim', 'brasil'],
            videoUrl: '',
            thumbnailUrl: card.thumbnailUrl,
            durationSeconds: 24,
            likesCount: 842,
            viewsCount: 12800,
            commentsCount: 73,
            userLiked: false,
          ),
      ];

  @override
  final String id;
  final List<ShortVideo> _items;

  @override
  bool get supportsComments => false;

  @override
  bool get supportsExternalShare => false;

  @override
  Future<ShortsFeedPage> getFeed({String? cursor, int perPage = 10}) async {
    return ShortsFeedPage(
      items: cursor == null ? _items.take(perPage).toList() : const [],
      hasMore: false,
      nextCursor: null,
    );
  }

  @override
  Future<void> registerView(String shortId) async {}

  @override
  Future<void> setInterest(
    String shortId, {
    required bool interested,
    String? reason,
    String? note,
  }) async {}

  @override
  Future<void> reportShort(String shortId, String reason) async {}

  @override
  Future<void> clearInterest(String shortId) async {}

  @override
  Future<void> withdrawReport(String shortId) async {}

  @override
  Future<ExploreLikeResult> toggleLike(String shortId) async =>
      (liked: true, likesCount: 843);
}
