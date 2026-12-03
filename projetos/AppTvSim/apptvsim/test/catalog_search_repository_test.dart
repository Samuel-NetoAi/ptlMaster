import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/home/data/catalog_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
  });
  test(
    'typed catalog follows cursors and remains compatible with old API',
    () async {
      final cursors = <Object?>[];
      var legacy = false;
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            cursors.add(options.queryParameters['cursor']);
            final second = options.queryParameters['cursor'] == 'next';
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': [
                    {
                      'id': second ? 'b' : 'a',
                      'title': 'Filme',
                      'type': 'movie',
                      'release_year': 2026,
                      'is_premium': false,
                      'thumbnail_url': 'https://catalog/image.webp',
                    },
                  ],
                  if (!legacy)
                    'meta': {
                      'has_more': !second,
                      'next_cursor': second ? null : 'next',
                    },
                },
              ),
            );
          },
        ),
      );
      expect(
        (await CatalogRepository.instance.getMovies()).map((card) => card.id),
        ['a', 'b'],
      );
      expect(cursors, [null, 'next']);
      legacy = true;
      cursors.clear();
      expect(
        (await CatalogRepository.instance.getMovies()).map((card) => card.id),
        ['a'],
      );
      expect(cursors, [null]);
    },
  );

  test(
    'editorial shelf loads remaining pages and reads hidden categories',
    () async {
      Map<String, Object> item(String id) => {
        'id': id,
        'title': 'Filme',
        'type': 'movie',
        'release_year': 2026,
        'is_premium': false,
        'thumbnail_url': 'https://catalog/image.webp',
      };
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                data: options.path == '/catalog'
                    ? {
                        'data': [
                          {
                            'category': {
                              'slug': 'selection',
                              'name': 'Seleção',
                            },
                            'items': [item('a')],
                            'has_more': true,
                          },
                        ],
                        'meta': {
                          'hidden_categories': [
                            {'slug': 'action', 'name': 'Ação'},
                          ],
                        },
                      }
                    : {
                        'data': [item('a'), item('b')],
                        'meta': {'has_more': false, 'next_cursor': null},
                      },
              ),
            );
          },
        ),
      );
      final shelves = await CatalogRepository.instance.getEditorialShelves();
      expect(shelves.first.items.map((card) => card.id), ['a', 'b']);
      expect(shelves.last.title, 'Ação');
      expect(shelves.last.isVisible, false);
    },
  );

  test(
    'pagination keeps the original channel after selection changes',
    () async {
      SharedPreferences.setMockInitialValues({});
      await CanalStore.instance.select(
        const Canal(
          id: 'channel-a',
          slug: 'tv-sim-brasil',
          name: 'TV Sim',
          logoUrl: '',
          headerLogoUrl: null,
          color: '#000000',
          tagline: null,
          displayOrder: 0,
        ),
      );
      addTearDown(CanalStore.instance.clear);
      final channels = <Object?>[];
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            channels.add(options.headers['X-Canal']);
            expect(options.extra['skipCanal'], true);
            await CanalStore.instance.clear();
            final second = options.queryParameters['cursor'] == 'next';
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': <Object>[],
                  'meta': {
                    'has_more': !second,
                    'next_cursor': second ? null : 'next',
                  },
                },
              ),
            );
          },
        ),
      );
      await CatalogRepository.instance.getMovies();
      expect(channels, ['channel-a', 'channel-a']);
    },
  );

  test(
    'search keeps API titles without artwork and sends the full query',
    () async {
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/catalog/search');
            expect(options.queryParameters['q'], 'Te Conto Uai');
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': [
                    {
                      'id': 'new-program',
                      'title': 'Programa sem capa',
                      'type': 'series',
                      'release_year': 2026,
                      'is_premium': false,
                      'thumbnail_url': null,
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final result = await CatalogRepository.instance.searchCatalog(
        '  Te Conto Uai  ',
      );
      expect(result.single.title, 'Programa sem capa');
    },
  );
  test(
    'network failures propagate instead of pretending no titles matched',
    () async {
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );
      await expectLater(
        CatalogRepository.instance.searchCatalog('programa'),
        throwsA(isA<DioException>()),
      );
    },
  );
  test(
    'recém-adicionados pede 30 dias e descarta o que não é do último mês',
    () async {
      ApiClient.instance.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/catalog/new-releases');
            expect(options.queryParameters['days'], 30);
            Map<String, dynamic> item(String id, String? publishedAt) => {
              'id': id,
              'title': id,
              'type': 'series',
              'release_year': 2026,
              'is_premium': false,
              'thumbnail_url': 'https://img/$id.jpg',
              'published_at': publishedAt,
            };
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': [
                    item('novo', '2026-11-10T12:00:00Z'),
                    item('antigo', '2026-09-01T12:00:00Z'),
                    // API antiga: sem data, não pode virar "novidade".
                    item('sem-data', null),
                  ],
                },
              ),
            );
          },
        ),
      );
      final result = await CatalogRepository.instance.getRecentlyAdded(
        now: DateTime.utc(2026, 11, 19),
      );
      expect(result.map((c) => c.id), ['novo']);
    },
  );
}
