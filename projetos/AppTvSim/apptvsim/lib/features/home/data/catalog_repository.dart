import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../canais/data/canal_store.dart';
import '../../../app/widgets/title_artwork_image.dart';
import 'models/content_card.dart';
import 'models/content_detail.dart';
import 'models/content_tag.dart';
import 'models/home_catalog_classification.dart';

class CatalogRepository {
  CatalogRepository._();
  static final instance = CatalogRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<List<ContentCard>> getTrending() =>
      _fetchList('/catalog/trending', params: {'limit': 10});

  Future<List<ContentCard>> getNewReleases() => getRecentlyAdded();

  /// Período em que um título conta como novo na Busca.
  static const recentlyAddedWindow = Duration(days: 30);

  /// Títulos publicados no último mês, mais recente primeiro. Confere a data
  /// aqui também: uma API antiga ignora `days` e devolveria o catálogo
  /// inteiro por ano de lançamento — melhor seção vazia que "novidade" falsa.
  Future<List<ContentCard>> getRecentlyAdded({DateTime? now}) async {
    final cards = await _fetchList(
      '/catalog/new-releases',
      params: {'days': recentlyAddedWindow.inDays, 'limit': 50},
    );
    final instant = now ?? DateTime.now();
    final cutoff = instant.subtract(recentlyAddedWindow);
    return cards.where((card) {
      final published = card.publishedAt;
      return published != null &&
          !published.isBefore(cutoff) &&
          !published.isAfter(instant);
    }).toList()..sort((a, b) => b.publishedAt!.compareTo(a.publishedAt!));
  }

  Future<List<ContentCard>> getMovies() => _fetchList(
    '/catalog',
    params: {
      'type': 'movie',
      'sort': 'popularity',
      'limit': 50,
      'paginate': true,
    },
  );

  Future<List<ContentCard>> getSeries() async {
    final groups = await Future.wait([
      _fetchList(
        '/catalog',
        params: {
          'type': 'series',
          'sort': 'popularity',
          'limit': 50,
          'paginate': true,
        },
      ),
      _fetchList(
        '/catalog',
        params: {
          'type': 'miniseries',
          'sort': 'popularity',
          'limit': 50,
          'paginate': true,
        },
      ),
    ]);
    return HomeCatalogClassification.unique(groups.expand((items) => items));
  }

  Future<List<CatalogShelf>> getEditorialShelves() async {
    final options = _catalogOptions();
    final response = await _dio.get(
      '/catalog',
      queryParameters: {'limit': 50},
      options: options,
    );
    final shelves = <CatalogShelf>[];
    for (final raw in response.data['data'] as List) {
      final json = raw as Map<String, dynamic>;
      final shelf = CatalogShelf.fromJson(json);
      if (json['has_more'] != true) {
        shelves.add(shelf);
        continue;
      }
      final items = <ContentCard>[];
      final cursors = <String>{};
      String? cursor;
      do {
        final page = await _dio.get(
          '/catalog/category/${Uri.encodeComponent(shelf.id)}',
          queryParameters: {'per_page': 100, 'cursor': ?cursor},
          options: options,
        );
        items.addAll(
          (page.data['data'] as List).map(
            (item) => ContentCard.fromJson(item as Map<String, dynamic>),
          ),
        );
        cursor = page.data['meta']?['has_more'] == true
            ? (page.data['meta']?['next_cursor'] as String?)
            : null;
        if (cursor != null && !cursors.add(cursor)) {
          throw StateError('Cursor repetido na categoria');
        }
      } while (cursor != null);
      shelves.add(
        CatalogShelf(
          id: shelf.id,
          title: shelf.title,
          items: HomeCatalogClassification.unique(items),
          homeRole: shelf.homeRole,
        ),
      );
    }
    return [
      ...shelves,
      for (final hidden
          in (response.data['meta']?['hidden_categories'] as List? ?? const []))
        CatalogShelf(
          id: hidden['slug'] as String,
          title: hidden['name'] as String,
          items: const [],
          isVisible: false,
        ),
    ];
  }

  Future<List<ContentCard>> getDocumentaries() => _fetchList(
    '/catalog',
    params: {
      'type': 'doc',
      'sort': 'popularity',
      'limit': 50,
      'paginate': true,
    },
  );

  Future<List<ContentTag>> getHomeTags() async {
    try {
      final response = await _dio.get('/catalog/tags');
      final data = response.data['data'] as List;
      return data
          .map((e) => ContentTag.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      developer.log('GET /catalog/tags falhou: $e', name: 'CatalogRepository');
      return const [];
    }
  }

  Future<List<ContentCard>> searchCatalog(String query) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    return _fetchList(
      '/catalog/search',
      params: {'q': normalized},
      requireThumbnail: false,
      propagateErrors: true,
    );
  }

  Future<ContentDetail> getContentDetail(String id) async {
    try {
      final response = await _dio.get('/content/$id');
      final data = response.data['data'] as Map<String, dynamic>;
      return ContentDetail.fromJson(data);
    } catch (e) {
      developer.log('GET /content/$id falhou: $e', name: 'CatalogRepository');
      throw Exception('Content detail not found for id=$id');
    }
  }

  // Fixa o canal entre páginas mesmo se o usuário trocar de canal no launcher.
  Options _catalogOptions() {
    final canalId = CanalStore.instance.current?.id;
    return Options(headers: {'X-Canal': ?canalId}, extra: {'skipCanal': true});
  }

  Future<List<ContentCard>> _fetchList(
    String path, {
    Map<String, dynamic>? params,
    bool requireThumbnail = true,
    bool propagateErrors = false,
  }) async {
    try {
      final options = _catalogOptions();
      final cards = <ContentCard>[];
      final cursors = <String>{};
      String? cursor;
      do {
        final response = await _dio.get(
          path,
          queryParameters: {...?params, 'cursor': ?cursor},
          options: options,
        );
        final data = response.data['data'] as List;
        cards.addAll(
          data
              .map((item) => ContentCard.fromJson(item as Map<String, dynamic>))
              .where(
                (card) => !requireThumbnail || card.thumbnailUrl.isNotEmpty,
              ),
        );
        final meta = response.data['meta'] as Map?;
        cursor = params?['paginate'] == true && meta?['has_more'] == true
            ? (meta?['next_cursor'] as String?)
            : null;
        if (cursor != null && !cursors.add(cursor)) {
          throw StateError('Cursor repetido no catálogo');
        }
      } while (cursor != null);
      TitleArtworkImage.prefetch(cards.map((c) => c.titleArtworkUrl));
      return cards;
    } catch (e) {
      developer.log('GET $path falhou: $e', name: 'CatalogRepository');
      if (propagateErrors) rethrow;
      return const [];
    }
  }
}
