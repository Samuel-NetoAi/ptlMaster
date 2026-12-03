import '../data/models/content_card.dart';

/// Porta de catálogo consumida pela superfície canônica Buscar.
///
/// Resultados, sugestões e populares mudam por tenant. Campo, agrupamento,
/// histórico, estados e geometria continuam pertencendo à mesma SearchPage.
abstract interface class SearchCatalogSource {
  String get id;

  /// Somente fontes com IDs publicados podem abrir a rota de detalhes.
  bool get supportsContentNavigation;

  Future<List<ContentCard>> search(String query);

  Future<List<ContentCard>> getSuggestions();

  Future<List<ContentCard>> getPopular();

  /// "Títulos adicionados recentemente": publicados no último mês.
  Future<List<ContentCard>> getRecentlyAdded();
}
