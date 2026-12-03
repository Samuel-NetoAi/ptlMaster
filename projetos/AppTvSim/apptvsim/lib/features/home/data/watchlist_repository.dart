import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/session_service.dart';
import '../../../app/services/watchlist_storage.dart';
import 'catalog_repository.dart';
import 'models/watchlist_entry.dart';

class WatchlistRepository {
  WatchlistRepository._();
  static final instance = WatchlistRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<List<WatchlistEntry>> getWatchlist() async {
    final revision = SessionService.instance.revision;
    final hasToken = await AuthStorage.instance.hasToken();
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    if (!hasToken) {
      return _getLocalWatchlist();
    }

    final response = await _dio.get(
      '/watchlist',
      options: Options(extra: {'sessionRevision': revision}),
    );
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    final data = response.data['data'] as List;
    return data
        .map((item) => WatchlistEntry.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<WatchlistEntry>> add(String contentId) async {
    final revision = SessionService.instance.revision;
    final hasToken = await AuthStorage.instance.hasToken();
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    if (!hasToken) {
      return _updateLocal(contentId, add: true);
    }
    await _dio.post(
      '/watchlist',
      data: {'content_id': contentId},
      options: Options(extra: {'sessionRevision': revision}),
    );
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    return getWatchlist();
  }

  Future<List<WatchlistEntry>> remove(String contentId) async {
    final revision = SessionService.instance.revision;
    final hasToken = await AuthStorage.instance.hasToken();
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    if (!hasToken) {
      return _updateLocal(contentId, add: false);
    }
    await _dio.delete(
      '/watchlist/$contentId',
      options: Options(extra: {'sessionRevision': revision}),
    );
    if (!SessionService.instance.isCurrent(revision)) {
      throw StateError('Sessão alterada.');
    }
    return getWatchlist();
  }

  Future<bool> contains(String contentId) async {
    final items = await getWatchlist();
    return items.any((item) => item.contentId == contentId);
  }

  Future<List<WatchlistEntry>> _getLocalWatchlist() async {
    final ids = await WatchlistStorage.instance.getIds();
    // Future.wait preserva a ordem de `ids` no resultado, então a lista
    // continua "mais recente primeiro" mesmo buscando os detalhes em paralelo.
    final entries = await Future.wait(
      ids.map((id) async {
        try {
          final detail = await CatalogRepository.instance.getContentDetail(id);
          return WatchlistEntry(
            id: id,
            contentId: id,
            addedAt: null,
            content: detail.toCard(),
          );
        } catch (_) {
          return null;
        }
      }),
    );
    return entries.whereType<WatchlistEntry>().toList();
  }

  Future<List<WatchlistEntry>> _updateLocal(
    String contentId, {
    required bool add,
  }) async {
    await WatchlistStorage.instance.updateIds(
      (ids) => add
          ? <String>[contentId, ...ids.where((id) => id != contentId)]
          : ids.where((id) => id != contentId).toList(),
    );
    return _getLocalWatchlist();
  }
}
