import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shorts/presentation/providers/short_providers.dart';

import '../../../app/widgets/channel_hero_carousel.dart';
import '../../canais/domain/canal.dart';
import '../../shorts/data/tv_sim_explore_feed_source.dart';
import '../../shorts/data/models/short_video.dart';
import '../../shorts/domain/explore_feed_source.dart';
import 'catalog_repository.dart';
import 'models/content_card.dart';
import 'models/content_tag.dart';
import 'models/home_catalog_classification.dart';
import 'models/home_discovery_policy.dart';
import 'tv_sim_search_catalog_source.dart';
import '../domain/search_catalog_source.dart';
import '../presentation/providers/catalog_providers.dart';
import '../presentation/sources/home_data_source.dart';
import '../presentation/sources/library_data_source.dart';

/// Fontes de dado "canais como objetos" — mesmo corpo de
/// `PartnerPublishedHomeDataSource`/`PartnerPublished*` (`features/partners/
/// data/partner_published_sources.dart`), só parametrizadas por [Canal]
/// completo em vez de uma string `partnerId` presa a um registro hardcoded.
/// Delegam pros mesmos repositórios reais que a TV Sim Brasil usa — já
/// implicitamente escopados por canal via `X-Canal` ambiente
/// (`AuthInterceptor` lê `CanalStore.instance.current`), então nenhum
/// branch por canal é necessário aqui.
final _canalTagsProvider = FutureProvider.family<List<ContentTag>, String>(
  (ref, canalId) => CatalogRepository.instance.getHomeTags(),
);
final _canalTrendingProvider = FutureProvider.family<List<ContentCard>, String>(
  (ref, canalId) => CatalogRepository.instance.getTrending(),
);
final _canalReleasesProvider = FutureProvider.family<List<ContentCard>, String>(
  (ref, canalId) => CatalogRepository.instance.getNewReleases(),
);
final _canalMoviesProvider = FutureProvider.family<List<ContentCard>, String>(
  (ref, canalId) => CatalogRepository.instance.getMovies(),
);
final _canalSeriesProvider = FutureProvider.family<List<ContentCard>, String>(
  (ref, canalId) => CatalogRepository.instance.getSeries(),
);
final _canalDocsProvider = FutureProvider.family<List<ContentCard>, String>(
  (ref, canalId) => CatalogRepository.instance.getDocumentaries(),
);

final _canalEditorialProvider =
    FutureProvider.family<List<CatalogShelf>, String>(
      (ref, canalId) => CatalogRepository.instance.getEditorialShelves(),
    );

class CanalHomeDataSource implements HomeDataSource {
  const CanalHomeDataSource(this.canal);

  final Canal canal;

  @override
  String get id => canal.id;

  @override
  bool get supportsContentNavigation => true;

  @override
  bool get useThemeSurfaces => canal.slug != 'tv-sim-brasil';

  @override
  HomeSections watch(WidgetRef ref) {
    final publishedTrending = ref.watch(_canalTrendingProvider(canal.id));
    final releases = ref.watch(_canalReleasesProvider(canal.id));
    final editorial = ref.watch(_canalEditorialProvider(canal.id));
    final heroCards = HomeDiscoveryPolicy.hero(
      editorial.value ?? const [],
      publishedTrending.value ?? const [],
    );
    return HomeSections(
      usesDiscoveryLayout: true,
      categories: discoveryTags(ref.watch(_canalTagsProvider(canal.id))),
      hero: heroCards.isNotEmpty
          ? AsyncData([for (final card in heroCards) _heroEntry(card)])
          : publishedTrending.whenData(
              (cards) => [
                for (final card in cards.take(HomeDiscoveryPolicy.heroLimit))
                  _heroEntry(card),
              ],
            ),
      exclusivesTitle: 'Exclusivos ${canal.name}',
      exclusives: releases,
      topTenTitle: 'Top 10 ${canal.name}',
      topTen: publishedTrending,
      continueWatching: ref.watch(continueWatchingProvider),
      watchlist: ref.watch(
        watchlistControllerProvider.select(
          (value) => value.whenData(
            (items) => [for (final item in items) item.content],
          ),
        ),
      ),
      browseShelves: discoveryBrowseShelves(
        movies: ref.watch(_canalMoviesProvider(canal.id)),
        series: ref.watch(_canalSeriesProvider(canal.id)),
        documentaries: ref.watch(_canalDocsProvider(canal.id)),
        editorial: editorial,
      ),
      shelves: discoveryHomeShelves(
        movies: ref.watch(_canalMoviesProvider(canal.id)),
        series: ref.watch(_canalSeriesProvider(canal.id)),
        documentaries: ref.watch(_canalDocsProvider(canal.id)),
        recent: releases,
        editorial: editorial,
        highlightsTitle: 'Destaques ${canal.name}',
      ),
    );
  }

  @override
  Future<void> refresh(WidgetRef ref) async {
    ref.invalidate(_canalEditorialProvider(canal.id));
    ref.invalidate(_canalTagsProvider(canal.id));
    ref.invalidate(_canalTrendingProvider(canal.id));
    ref.invalidate(_canalReleasesProvider(canal.id));
    ref.invalidate(_canalMoviesProvider(canal.id));
    ref.invalidate(_canalSeriesProvider(canal.id));
    ref.invalidate(_canalDocsProvider(canal.id));
    ref.invalidate(continueWatchingProvider);
    ref.invalidate(watchlistControllerProvider);
    await Future.wait([
      ref
          .read(_canalEditorialProvider(canal.id).future)
          .catchError((Object _) => <CatalogShelf>[]),
      ref.read(_canalTagsProvider(canal.id).future),
      ref.read(_canalTrendingProvider(canal.id).future),
      ref.read(_canalReleasesProvider(canal.id).future),
      ref.read(_canalMoviesProvider(canal.id).future),
      ref.read(_canalSeriesProvider(canal.id).future),
      ref.read(_canalDocsProvider(canal.id).future),
      ref.read(continueWatchingProvider.future),
      ref.read(watchlistControllerProvider.future),
    ]);
  }
}

HomeHeroEntry _heroEntry(ContentCard card) => HomeHeroEntry(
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
    previewUrl: card.previewUrl,
  ),
  imageSource: card.heroArtworkUrl,
  contentType: card.type,
  supportsNavigation: card.supportsNavigation,
);

class CanalSearchCatalogSource implements SearchCatalogSource {
  const CanalSearchCatalogSource(this.canal);

  final Canal canal;

  @override
  String get id => canal.id;

  @override
  bool get supportsContentNavigation => true;

  @override
  Future<List<ContentCard>> search(String query) =>
      tvSimSearchCatalogSource.search(query);

  @override
  Future<List<ContentCard>> getSuggestions() =>
      tvSimSearchCatalogSource.getSuggestions();

  @override
  Future<List<ContentCard>> getPopular() =>
      tvSimSearchCatalogSource.getPopular();

  @override
  Future<List<ContentCard>> getRecentlyAdded() =>
      tvSimSearchCatalogSource.getRecentlyAdded();
}

class CanalLibraryDataSource implements LibraryDataSource {
  const CanalLibraryDataSource(this.canal);

  final Canal canal;

  @override
  String get id => canal.id;

  @override
  bool get supportsContentNavigation => true;

  // Downloads offline (B.3) já são isolados por conta/API/canal.
  @override
  bool get supportsDownloadedEpisodes => true;

  @override
  LibrarySections watch(WidgetRef ref) => LibrarySections(
    favorites: ref.watch(watchlistControllerProvider),
    favoriteShorts: ref.watch(favoriteShortsProvider),
    downloads: ref.watch(downloadsProvider),
    continueWatching: ref.watch(continueWatchingProvider),
  );
}

class CanalExploreFeedSource implements ExploreFeedSource {
  const CanalExploreFeedSource(this.canal);

  final Canal canal;

  @override
  String get id => '${canal.id}-shorts';

  @override
  bool get supportsComments => true;

  @override
  bool get supportsExternalShare => true;

  @override
  Future<ShortsFeedPage> getFeed({String? cursor, int perPage = 10}) =>
      tvSimExploreFeedSource.getFeed(cursor: cursor, perPage: perPage);

  @override
  Future<ExploreLikeResult> toggleLike(String shortId) =>
      tvSimExploreFeedSource.toggleLike(shortId);

  @override
  Future<void> registerView(String shortId) =>
      tvSimExploreFeedSource.registerView(shortId);

  @override
  Future<void> setInterest(
    String shortId, {
    required bool interested,
    String? reason,
    String? note,
  }) => tvSimExploreFeedSource.setInterest(
    shortId,
    interested: interested,
    reason: reason,
    note: note,
  );

  @override
  Future<void> reportShort(String shortId, String reason) =>
      tvSimExploreFeedSource.reportShort(shortId, reason);

  @override
  Future<void> clearInterest(String shortId) =>
      tvSimExploreFeedSource.clearInterest(shortId);

  @override
  Future<void> withdrawReport(String shortId) =>
      tvSimExploreFeedSource.withdrawReport(shortId);
}
