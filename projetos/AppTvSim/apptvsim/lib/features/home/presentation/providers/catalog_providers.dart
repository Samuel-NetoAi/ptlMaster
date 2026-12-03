import 'package:flutter/foundation.dart';
import '../../../../app/services/session_scope.dart';
import '../../../../app/services/session_service.dart';
import '../../../../app/services/auth_storage.dart';
import '../../../canais/data/canal_store.dart';
import '../../../player/data/player_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/services/offline/offline_download.dart';
import '../../../../app/services/offline/offline_downloads.dart';

import '../../data/catalog_repository.dart';
import '../../data/models/content_card.dart';
import '../../data/models/content_detail.dart';
import '../../data/models/content_tag.dart';
import '../../data/models/home_catalog_classification.dart';
import '../../data/models/progress_entry.dart';
import '../../data/models/watchlist_entry.dart';
import '../../data/progress_repository.dart';
import '../../data/watchlist_repository.dart';

/// Sample repetitions require an explicit debug opt-in with
/// --dart-define=RECOMMENDATIONS_SAMPLE_MODE=true. Release always deduplicates.
final recommendationSampleModeProvider = Provider<bool>(
  (ref) =>
      kDebugMode &&
      const bool.fromEnvironment(
        'RECOMMENDATIONS_SAMPLE_MODE',
        defaultValue: false,
      ),
);

final catalogEditorialShelvesProvider = FutureProvider<List<CatalogShelf>>((
  ref,
) {
  return CatalogRepository.instance.getEditorialShelves();
});

final catalogTrendingProvider = FutureProvider<List<ContentCard>>((ref) {
  return CatalogRepository.instance.getTrending();
});

final catalogNewReleasesProvider = FutureProvider<List<ContentCard>>((ref) {
  return CatalogRepository.instance.getNewReleases();
});

final catalogMoviesProvider = FutureProvider<List<ContentCard>>((ref) {
  return CatalogRepository.instance.getMovies();
});

final catalogSeriesProvider = FutureProvider<List<ContentCard>>((ref) {
  return CatalogRepository.instance.getSeries();
});

/// Registros de download offline da conta/canal atuais (B.3). Atualiza a
/// cada mudança de estado/progresso do serviço.
final offlineDownloadsProvider = Provider<List<OfflineDownload>>((ref) {
  final service = OfflineDownloads.instance;
  void changed() => ref.invalidateSelf();
  service.addListener(changed);
  ref.onDispose(() => service.removeListener(changed));
  return service.items;
});

/// Biblioteca "Baixados": um card por conteúdo com algum download, montado
/// só com metadados locais para funcionar sem rede.
final downloadsProvider = FutureProvider<List<ContentCard>>((ref) async {
  final items = ref.watch(offlineDownloadsProvider);
  final cards = <String, ContentCard>{};
  for (final item in items) {
    cards.putIfAbsent(
      item.contentId,
      () => ContentCard(
        id: item.contentId,
        title: item.contentTitle,
        type: item.contentType,
        thumbnailUrl: item.posterUrl,
        releaseYear: 0,
        isPremium: false,
      ),
    );
  }
  return cards.values.toList();
});

final catalogDocumentariesProvider = FutureProvider<List<ContentCard>>((ref) {
  return CatalogRepository.instance.getDocumentaries();
});

final catalogHomeTagsProvider = FutureProvider<List<ContentTag>>((ref) {
  return CatalogRepository.instance.getHomeTags();
});

// Recarrega os dados pessoais quando muda a sessão ou o canal ativo.
final libraryScopeProvider = Provider<Object>((ref) {
  ref.watch(sessionScopeProvider);
  void changed() => ref.invalidateSelf();
  CanalStore.instance.addListener(changed);
  ref.onDispose(() {
    CanalStore.instance.removeListener(changed);
  });
  return Object();
});

final continueWatchingProvider = FutureProvider<List<ProgressEntry>>((ref) {
  ref.watch(libraryScopeProvider);
  final subscription = PlayerRepository.instance.progressChanges.listen((_) {
    ref.invalidateSelf();
  });
  ref.onDispose(subscription.cancel);
  return () async {
    if (SessionService.instance.isEnding ||
        !await AuthStorage.instance.hasToken()) {
      return <ProgressEntry>[];
    }
    return ProgressRepository.instance.getContinueWatching();
  }();
});

final contentDetailProvider = FutureProvider.autoDispose
    .family<ContentDetail, String>((ref, id) {
      return CatalogRepository.instance.getContentDetail(id);
    });

class WatchlistController extends AsyncNotifier<List<WatchlistEntry>> {
  @override
  Future<List<WatchlistEntry>> build() {
    ref.watch(libraryScopeProvider);
    if (SessionService.instance.isEnding) return Future.value([]);
    return WatchlistRepository.instance.getWatchlist();
  }

  bool _mutating = false;

  Future<void> add(String contentId) => _update(contentId, add: true);

  Future<void> remove(String contentId) => _update(contentId, add: false);

  Future<void> _update(String contentId, {required bool add}) async {
    if (_mutating) return;
    _mutating = true;
    final scope = ref.read(libraryScopeProvider);
    bool isCurrentScope() =>
        ref.mounted && identical(scope, ref.read(libraryScopeProvider));
    try {
      final current = await future;
      try {
        final updated = add
            ? await WatchlistRepository.instance.add(contentId)
            : await WatchlistRepository.instance.remove(contentId);
        if (isCurrentScope()) state = AsyncValue.data(updated);
      } catch (_) {
        if (isCurrentScope()) state = AsyncValue.data(current);
        rethrow;
      }
    } finally {
      _mutating = false;
    }
  }

  Future<void> toggle(String contentId) async {
    await future;
    if (contains(contentId)) {
      await remove(contentId);
    } else {
      await add(contentId);
    }
  }

  bool contains(String contentId) {
    final items = state.value ?? const <WatchlistEntry>[];
    return items.any((item) => item.contentId == contentId);
  }
}

final watchlistControllerProvider =
    AsyncNotifierProvider<WatchlistController, List<WatchlistEntry>>(
      WatchlistController.new,
    );

final watchlistCardsProvider = Provider<AsyncValue<List<ContentCard>>>((ref) {
  final watchlist = ref.watch(watchlistControllerProvider);
  return watchlist.whenData(
    (items) => items.map((entry) => entry.content).toList(),
  );
});
