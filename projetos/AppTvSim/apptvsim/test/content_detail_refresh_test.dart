import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'reopening content fetches new episodes from API instead of cached details',
    () async {
      ApiClient.init();
      final dio = ApiClient.instance.dio;
      dio.interceptors.clear();
      var requests = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests++;
            handler.resolve(
              Response(
                requestOptions: options,
                data: {
                  'data': {
                    'id': 'program',
                    'title': 'Nome do banco',
                    'type': 'series',
                    'thumbnail_url': 'https://example.com/program-cover.jpg',
                    'synopsis': '',
                    'release_year': 2026,
                    'is_premium': false,
                    'seasons': [
                      {
                        'id': 'season',
                        'title': 'Temporada do banco',
                        'release_year': 2026,
                        'episodes': List.generate(
                          requests,
                          (i) => {
                            'id': 'ep-$i',
                            'number': i + 1,
                            'title': 'Título $i do banco',
                            'synopsis': '',
                            'duration_minutes': 30,
                          },
                        ),
                      },
                    ],
                  },
                },
              ),
            );
          },
        ),
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final provider = contentDetailProvider('program');
      final firstListener = container.listen(provider, (_, _) {});
      final first = await container.read(provider.future);
      expect(first.orderedEpisodes.length, 1);
      firstListener.close();
      await container.pump();

      final secondListener = container.listen(provider, (_, _) {});
      final updated = await container.read(provider.future);
      expect(updated.title, 'Nome do banco');
      expect(
        updated.orderedEpisodes.last.thumbnailUrl,
        'https://example.com/program-cover.jpg',
      );
      expect(updated.orderedEpisodes.map((ep) => ep.id), ['ep-0', 'ep-1']);
      expect(updated.orderedEpisodes.last.title, 'Título 1 do banco');
      expect(requests, 2);
      secondListener.close();
    },
  );
}
