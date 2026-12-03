import 'personal_data_storage.dart';

class SearchHistoryStorage {
  SearchHistoryStorage._();
  static final instance = SearchHistoryStorage._();
  List<String> _legacy(String scope) =>
      scope.isEmpty || scope == 'tv-sim-brasil'
      ? ['recent_searches']
      : [
          'recent_searches:${scope.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '-')}',
        ];
  Future<List<String>> getRecentSearches({String scope = 'tv-sim-brasil'}) =>
      PersonalDataStorage.instance.read(
        'search',
        canalId: scope,
        legacyKeys: _legacy(scope),
      );

  /// Salva [query] no topo. [replaces] some da lista junto: é o termo que a
  /// mesma digitação gravou antes ("jer" virando "jerusa").
  Future<void> saveSearch(
    String query, {
    String scope = 'tv-sim-brasil',
    String? replaces,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final drop = {trimmed.toLowerCase(), ?replaces?.trim().toLowerCase()};
    await PersonalDataStorage.instance.update(
      'search',
      (values) => [
        trimmed,
        ...values.where((value) => !drop.contains(value.toLowerCase())),
      ].take(8).toList(),
      canalId: scope,
      legacyKeys: _legacy(scope),
    );
  }

  Future<void> clear({String scope = 'tv-sim-brasil'}) =>
      PersonalDataStorage.instance.clear('search', canalId: scope);
}
