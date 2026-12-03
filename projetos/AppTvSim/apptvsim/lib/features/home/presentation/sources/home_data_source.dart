import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/widgets/channel_hero_carousel.dart';
import '../../data/models/content_card.dart';
import '../../data/models/content_tag.dart';
import '../../data/models/home_catalog_classification.dart';
import '../../data/models/home_discovery_policy.dart';
import '../../data/models/progress_entry.dart';
import '../providers/catalog_providers.dart';

AsyncValue<List<ContentTag>> discoveryTags(AsyncValue<List<ContentTag>> tags) =>
    tags.whenData(
      (items) => [
        for (final tag in items)
          ContentTag(
            id: tag.id,
            slug: tag.slug,
            typeFilter: tag.typeFilter,
            sortOrder: tag.sortOrder,
            label: switch (tag.typeFilter) {
              null => 'Início',
              'series' => 'Séries e programas',
              'movie' => 'Filmes',
              'doc' => 'Documentários',
              _ => tag.label,
            },
          ),
      ],
    );

List<HomeShelfData> classifiedHomeShelves({
  required AsyncValue<List<ContentCard>> movies,
  required AsyncValue<List<ContentCard>> series,
  required AsyncValue<List<ContentCard>> documentaries,
  required AsyncValue<List<CatalogShelf>> editorial,
}) {
  final catalog = [
    movies,
    series,
    documentaries,
  ].expand((data) => data.value ?? const <ContentCard>[]);
  return [
    for (final shelf in HomeCatalogClassification.organize(
      catalog,
      editorial.value ?? const [],
    ))
      HomeShelfData(title: shelf.title, data: AsyncData(shelf.items)),
  ];
}

List<HomeShelfData> discoveryBrowseShelves({
  required AsyncValue<List<ContentCard>> movies,
  required AsyncValue<List<ContentCard>> series,
  required AsyncValue<List<ContentCard>> documentaries,
  required AsyncValue<List<CatalogShelf>> editorial,
}) {
  final catalog = [
    movies,
    series,
    documentaries,
  ].expand((data) => data.value ?? const <ContentCard>[]);
  return [
    for (final shelf in HomeCatalogClassification.organize(
      catalog,
      editorial.value ?? const [],
    ))
      if (shelf.homeRole == 'navigation' ||
          (shelf.homeRole == 'theme' &&
              !HomeDiscoveryPolicy.genericCategories.contains(
                HomeCatalogClassification.key(shelf.title),
              )))
        HomeShelfData(
          title: shelf.title,
          data: AsyncData(shelf.items),
          visibleItemCount: HomeDiscoveryPolicy.shelfLimit,
          isTheme: shelf.homeRole == 'theme',
        ),
  ];
}

List<HomeShelfData> discoveryHomeShelves({
  required AsyncValue<List<ContentCard>> movies,
  required AsyncValue<List<ContentCard>> series,
  required AsyncValue<List<ContentCard>> documentaries,
  required AsyncValue<List<ContentCard>> recent,
  required AsyncValue<List<CatalogShelf>> editorial,
  required String highlightsTitle,
}) {
  final catalog = [
    movies,
    series,
    documentaries,
  ].expand((data) => data.value ?? const <ContentCard>[]).toList();
  final categories = editorial.value ?? const <CatalogShelf>[];
  return [
    HomeShelfData(
      title: 'Novidades',
      data: recent,
      visibleItemCount: HomeDiscoveryPolicy.shelfLimit,
    ),
    HomeShelfData(
      title: highlightsTitle,
      visibleItemCount: HomeDiscoveryPolicy.shelfLimit,
      data: AsyncData(HomeDiscoveryPolicy.highlights(categories, catalog)),
    ),
    for (final shelf in HomeDiscoveryPolicy.themes(catalog, categories))
      HomeShelfData(
        title: shelf.title,
        data: AsyncData(shelf.items),
        visibleItemCount: HomeDiscoveryPolicy.shelfLimit,
        isTheme: true,
      ),
  ];
}

class HomeHeroEntry {
  const HomeHeroEntry({
    required this.item,
    required this.imageSource,
    this.contentType,
    this.imageAlignment = Alignment.center,
    this.supportsNavigation = true,
  });

  final ChannelHeroItem item;
  final String imageSource;
  final String? contentType;
  final Alignment imageAlignment;
  final bool supportsNavigation;
}

class HomeShelfData {
  const HomeShelfData({
    required this.title,
    required this.data,
    this.contentType,
    this.onlyWhenUnfiltered = false,
    this.visibleItemCount,
    this.repeatToFill = false,
    this.isTheme = false,
  });

  final String title;
  final AsyncValue<List<ContentCard>> data;
  final String? contentType;
  final bool onlyWhenUnfiltered;
  final int? visibleItemCount;
  final bool repeatToFill;
  final bool isTheme;
}

class HomeSections {
  const HomeSections({
    required this.categories,
    required this.hero,
    required this.exclusivesTitle,
    required this.exclusives,
    required this.topTenTitle,
    required this.topTen,
    required this.continueWatching,
    required this.watchlist,
    required this.shelves,
    this.usesDiscoveryLayout = false,
    this.browseShelves = const [],
  });

  final AsyncValue<List<ContentTag>> categories;
  final AsyncValue<List<HomeHeroEntry>> hero;
  final String exclusivesTitle;
  final AsyncValue<List<ContentCard>> exclusives;
  final String topTenTitle;
  final AsyncValue<List<ContentCard>> topTen;
  final AsyncValue<List<ProgressEntry>> continueWatching;
  final AsyncValue<List<ContentCard>> watchlist;
  final List<HomeShelfData> shelves;
  final bool usesDiscoveryLayout;
  final List<HomeShelfData> browseShelves;
}

/// Porta de conteúdo da Home canônica.
///
/// A estrutura visual não pertence ao tenant. A fonte fornece somente dados,
/// títulos editoriais e permissões para ações que dependem de backend.
abstract interface class HomeDataSource {
  String get id;
  bool get supportsContentNavigation;
  bool get useThemeSurfaces;

  HomeSections watch(WidgetRef ref);
  Future<void> refresh(WidgetRef ref);
}

const HomeDataSource tvSimHomeDataSource = TvSimHomeDataSource();

class TvSimHomeDataSource implements HomeDataSource {
  const TvSimHomeDataSource();

  @override
  String get id => 'tv-sim';

  @override
  bool get supportsContentNavigation => true;

  @override
  bool get useThemeSurfaces => false;

  @override
  HomeSections watch(WidgetRef ref) {
    final trending = ref.watch(catalogTrendingProvider);
    final newReleases = ref.watch(catalogNewReleasesProvider);

    final editorial = ref.watch(catalogEditorialShelvesProvider);
    final heroCards = HomeDiscoveryPolicy.hero(
      editorial.value ?? const [],
      trending.value ?? const [],
    );
    return HomeSections(
      usesDiscoveryLayout: true,
      categories: discoveryTags(ref.watch(catalogHomeTagsProvider)),
      hero: heroCards.isNotEmpty
          ? AsyncData([for (final card in heroCards) _heroEntryFromCard(card)])
          : trending.whenData(
              (cards) => [
                for (final card in cards.take(HomeDiscoveryPolicy.heroLimit))
                  _heroEntryFromCard(card),
              ],
            ),
      exclusivesTitle: 'Exclusivos da TV Sim',
      exclusives: newReleases,
      topTenTitle: 'Top 10 no Brasil',
      topTen: trending,
      continueWatching: ref.watch(continueWatchingProvider),
      watchlist: ref.watch(watchlistCardsProvider),
      browseShelves: discoveryBrowseShelves(
        movies: ref.watch(catalogMoviesProvider),
        series: ref.watch(catalogSeriesProvider),
        documentaries: ref.watch(catalogDocumentariesProvider),
        editorial: editorial,
      ),
      shelves: discoveryHomeShelves(
        movies: ref.watch(catalogMoviesProvider),
        series: ref.watch(catalogSeriesProvider),
        documentaries: ref.watch(catalogDocumentariesProvider),
        recent: newReleases,
        editorial: editorial,
        highlightsTitle: 'Destaques da TV Sim',
      ),
    );
  }

  @override
  Future<void> refresh(WidgetRef ref) async {
    ref.invalidate(catalogEditorialShelvesProvider);
    ref.invalidate(contentDetailProvider);
    ref.invalidate(catalogHomeTagsProvider);
    ref.invalidate(catalogTrendingProvider);
    ref.invalidate(catalogNewReleasesProvider);
    ref.invalidate(catalogMoviesProvider);
    ref.invalidate(catalogSeriesProvider);
    ref.invalidate(catalogDocumentariesProvider);
    ref.invalidate(continueWatchingProvider);
    ref.invalidate(watchlistControllerProvider);
    await Future.wait([
      ref
          .read(catalogEditorialShelvesProvider.future)
          .catchError((Object _) => <CatalogShelf>[]),
      ref.read(catalogHomeTagsProvider.future),
      ref.read(catalogTrendingProvider.future),
      ref.read(catalogNewReleasesProvider.future),
      ref.read(catalogMoviesProvider.future),
      ref.read(catalogSeriesProvider.future),
      ref.read(catalogDocumentariesProvider.future),
      ref.read(continueWatchingProvider.future),
      ref.read(watchlistControllerProvider.future),
    ]);
  }
}

HomeHeroEntry _heroEntryFromCard(ContentCard card) {
  return HomeHeroEntry(
    item: ChannelHeroItem(
      id: card.id,
      title: card.title,
      titleArtworkSource: card.titleArtworkUrl,
      titleEmbeddedInImage: card.titleEmbeddedInImage,
      subtitle: [
        card.genres.isNotEmpty ? card.genres.first : card.typeLabel,
        '${card.releaseYear}',
      ].join(' · '),
      rating: card.rating,
      badgeLabel: null,
      matchPercentage: null,
      qualityLabel: '',
      primaryActionLabel: 'Assistir agora',
      previewUrl: card.previewUrl,
    ),
    imageSource: card.heroArtworkUrl,
    contentType: card.type,
  );
}
