import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shorts/data/models/short_video.dart';
import '../../../shorts/presentation/providers/short_providers.dart';

import '../../data/models/content_card.dart';
import '../../data/models/progress_entry.dart';
import '../../data/models/watchlist_entry.dart';
import '../providers/catalog_providers.dart';

class LibrarySections {
  const LibrarySections({
    required this.favorites,
    required this.downloads,
    required this.continueWatching,
    this.favoriteShorts = const AsyncData([]),
  });

  final AsyncValue<List<WatchlistEntry>> favorites;
  final AsyncValue<List<ContentCard>> downloads;
  final AsyncValue<List<ProgressEntry>> continueWatching;
  final AsyncValue<List<ShortVideo>> favoriteShorts;
}

/// Fornece os dados da Biblioteca sem alterar seu esqueleto visual.
///
/// O canal principal continua observando os providers reais. Parceiros podem
/// fornecer dados próprios e declarar quais ações já estão publicadas.
abstract interface class LibraryDataSource {
  String get id;
  bool get supportsContentNavigation;
  bool get supportsDownloadedEpisodes;

  LibrarySections watch(WidgetRef ref);
}

const LibraryDataSource tvSimLibraryDataSource = TvSimLibraryDataSource();

class TvSimLibraryDataSource implements LibraryDataSource {
  const TvSimLibraryDataSource();

  @override
  String get id => 'tv-sim';

  @override
  bool get supportsContentNavigation => true;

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
