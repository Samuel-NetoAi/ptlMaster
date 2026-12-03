import '../domain/search_catalog_source.dart';
import 'catalog_repository.dart';
import 'models/content_card.dart';

const tvSimSearchCatalogSource = TvSimSearchCatalogSource();

class TvSimSearchCatalogSource implements SearchCatalogSource {
  const TvSimSearchCatalogSource();

  @override
  String get id => 'tv-sim-brasil';

  @override
  bool get supportsContentNavigation => true;

  @override
  Future<List<ContentCard>> search(String query) {
    return CatalogRepository.instance.searchCatalog(query);
  }

  @override
  Future<List<ContentCard>> getSuggestions() {
    return CatalogRepository.instance.getNewReleases();
  }

  @override
  Future<List<ContentCard>> getPopular() {
    return CatalogRepository.instance.getTrending();
  }

  @override
  Future<List<ContentCard>> getRecentlyAdded() {
    return CatalogRepository.instance.getRecentlyAdded();
  }
}
