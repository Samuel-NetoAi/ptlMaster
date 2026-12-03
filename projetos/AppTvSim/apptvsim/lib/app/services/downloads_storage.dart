import '../../features/canais/data/canal_store.dart';
import 'personal_data_storage.dart';

/// Exclusões legadas da simulação, por conta/API/canal. Não representa mídia
/// baixada e não alimenta a biblioteca enquanto download real não existir.
class DownloadsStorage {
  DownloadsStorage._();
  static final instance = DownloadsStorage._();
  List<String> get _legacy {
    final canal = CanalStore.instance.current;
    return [
      if (canal != null) 'removed_downloaded_episode_ids_v2_${canal.id}',
      if (canal?.slug == 'tv-sim-brasil') 'removed_downloaded_episode_ids',
    ];
  }

  Future<Set<String>> getRemovedEpisodeIds() async =>
      (await PersonalDataStorage.instance.read(
        'downloads',
        legacyKeys: _legacy,
      )).toSet();
  Future<void> removeEpisode(String episodeId) => removeEpisodes([episodeId]);
  Future<void> removeEpisodes(Iterable<String> episodeIds) async {
    final captured = episodeIds.toList();
    await PersonalDataStorage.instance.update(
      'downloads',
      (values) => {...values, ...captured}.toList(),
      legacyKeys: _legacy,
    );
  }

  Future<void> clear() => PersonalDataStorage.instance.clear('downloads');
  Future<void> migrateLegacyDataIfNeeded() async {
    await PersonalDataStorage.instance.initializeLegacyOwner();
    await getRemovedEpisodeIds();
  }
}
