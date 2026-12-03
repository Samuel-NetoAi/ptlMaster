import '../../features/canais/data/canal_store.dart';
import 'personal_data_storage.dart';

/// Favoritos locais separados por conta/API/canal. Favoritos autenticados de
/// VOD continuam vindo da API; esta lista também atende o modo visitante.
class WatchlistStorage {
  WatchlistStorage._();
  static final instance = WatchlistStorage._();
  List<String> get _legacy {
    final canal = CanalStore.instance.current;
    return [
      if (canal != null) 'watchlist_content_ids_v2_${canal.id}',
      if (canal?.slug == 'tv-sim-brasil') 'watchlist_content_ids',
    ];
  }

  Future<List<String>> getIds() =>
      PersonalDataStorage.instance.read('watchlist', legacyKeys: _legacy);
  Future<void> saveIds(List<String> ids) async {
    final captured = List<String>.of(ids);
    await PersonalDataStorage.instance.update(
      'watchlist',
      (_) => captured,
      legacyKeys: _legacy,
    );
  }

  Future<void> updateIds(List<String> Function(List<String>) change) async {
    await PersonalDataStorage.instance.update(
      'watchlist',
      change,
      legacyKeys: _legacy,
    );
  }

  Future<void> migrateLegacyDataIfNeeded() async {
    await PersonalDataStorage.instance.initializeLegacyOwner();
    await getIds();
  }
}
