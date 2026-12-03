import 'package:apptvsim/app/channel_availability.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:apptvsim/app/channel_page_contract.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/channel_theme_resolver.dart';
import 'package:apptvsim/app/theme/partner_theme_engine.dart';
import 'package:apptvsim/features/account/presentation/pages/account_settings_page.dart';
import 'package:apptvsim/features/auth/presentation/pages/welcome_page.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/communities/presentation/pages/communities_hub_page.dart';
import 'package:apptvsim/features/linha/presentation/pages/linha_tab.dart';
import 'package:apptvsim/features/shorts/data/tv_sim_explore_feed_source.dart';
import 'package:apptvsim/features/shorts/domain/explore_feed_source.dart';
import 'package:apptvsim/features/shorts/presentation/pages/explore_tab.dart';

import '../../data/canal_published_sources.dart';
import '../../data/tv_sim_search_catalog_source.dart';
import '../../domain/search_catalog_source.dart';
import '../pages/home_tab.dart';
import '../pages/live_tab.dart';
import '../pages/search_page.dart';
import '../sources/home_data_source.dart';
import '../sources/library_data_source.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/channel_shell.dart';

class MainShellPage extends StatelessWidget {
  const MainShellPage({
    super.key,
    this.canal,
    this.openSearchInitially = false,
    this.initialSearchQuery,
  });

  static const routeName = '/main';

  final Canal? canal;
  final bool openSearchInitially;
  final String? initialSearchQuery;

  @override
  Widget build(BuildContext context) {
    void openDtv() => context.push(WelcomePage.routeName);
    final requestedCanal = canal ?? CanalStore.instance.current;
    final selectedCanal =
        requestedCanal != null &&
            ChannelAvailability.allows(requestedCanal.slug)
        ? requestedCanal
        : null;
    final appearance = selectedCanal != null
        ? ChannelThemeResolver.resolve(selectedCanal)
        : ChannelAppearance.tvSimBrasil;
    final HomeDataSource homeDataSource = selectedCanal != null
        ? CanalHomeDataSource(selectedCanal)
        : tvSimHomeDataSource;
    final LibraryDataSource libraryDataSource = selectedCanal != null
        ? CanalLibraryDataSource(selectedCanal)
        : tvSimLibraryDataSource;
    final SearchCatalogSource searchCatalogSource = selectedCanal != null
        ? CanalSearchCatalogSource(selectedCanal)
        : tvSimSearchCatalogSource;
    final ExploreFeedSource exploreFeedSource = selectedCanal != null
        ? CanalExploreFeedSource(selectedCanal)
        : tvSimExploreFeedSource;
    final theme = PartnerThemeEngine.build(
      AppTheme.dark(appearance: appearance),
      appearance,
    );

    return Theme(
      data: theme,
      child: ChannelShell(
        systemUiStyleBuilder: (context, selectedPage, auxiliaryPageId) {
          return SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: theme.scaffoldBackgroundColor,
            systemNavigationBarIconBrightness: Brightness.light,
          );
        },
        pages: {
          ChannelPage.home: (context, navigation, active) => HomeTab(
            dataSource: homeDataSource,
            onLibraryTap: () => navigation.selectPage(ChannelPage.profile),
            onDtvTap: openDtv,
            onSearchTap: () => navigation.openAuxiliaryPage('search'),
          ),
          ChannelPage.live: (context, navigation, active) => _withHeader(
            context,
            LiveTab(
              active: active,
              showTopBar: false,
              onDtvTap: openDtv,
              scheduleScope: selectedCanal?.id ?? 'tv-sim-brasil',
            ),
          ),
          ChannelPage.explore: (context, navigation, active) => ExploreTab(
            active: active,
            feedSource: exploreFeedSource,
            onSearchTap: (query) =>
                navigation.openAuxiliaryPage('search', extra: query),
            onLinhaTap: () => navigation.openAuxiliaryPage('timeline'),
            onComunidadeTap: () => navigation.openAuxiliaryPage('communities'),
          ),
          ChannelPage.profile: (context, navigation, active) => ProfileTab(
            libraryDataSource: libraryDataSource,
            active: active,
            onDtvTap: () => context.push(WelcomePage.routeName),
          ),
        },
        auxiliaryPages: [
          ChannelAuxiliaryPage(
            id: 'search',
            bottomBarPage: ChannelPage.home,
            builder: (context, navigation, active) {
              final query = navigation.auxiliaryPageExtra as String?;
              return SearchPage(
                key: ValueKey('channel-search-${query ?? ''}'),
                initialQuery: query,
                autofocus: query == null,
                onDtvTap: openDtv,
                catalogSource: searchCatalogSource,
              );
            },
          ),
          ChannelAuxiliaryPage(
            id: 'timeline',
            bottomBarPage: ChannelPage.explore,
            builder: (context, navigation, active) => LinhaTab(
              active: active,
              onTendenciaTap: () => navigation.selectPage(ChannelPage.explore),
              onComunidadeTap: () =>
                  navigation.openAuxiliaryPage('communities'),
            ),
          ),
          ChannelAuxiliaryPage(
            id: 'communities',
            bottomBarPage: ChannelPage.explore,
            builder: (context, navigation, active) => CommunitiesHubPage(
              active: active,
              onTendenciaTap: () => navigation.selectPage(ChannelPage.explore),
              onLinhaTap: () => navigation.openAuxiliaryPage('timeline'),
            ),
          ),
        ],
        initialAuxiliaryPageId: openSearchInitially ? 'search' : null,
        initialAuxiliaryPageExtra: initialSearchQuery,
      ),
    );
  }

  Widget _withHeader(
    BuildContext context,
    Widget child, {
    VoidCallback? onSearchTap,
  }) {
    return Column(
      children: [
        AppTopBar(
          onDtvTap: () => context.push(WelcomePage.routeName),
          onSearchTap: onSearchTap,
        ),
        Expanded(child: child),
      ],
    );
  }
}
