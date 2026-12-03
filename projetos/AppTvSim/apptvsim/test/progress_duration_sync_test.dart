import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/progress_repository.dart';
import 'package:apptvsim/features/home/presentation/widgets/animated_progress_bar.dart';
import 'package:apptvsim/features/player/data/playback_duration_storage.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _incorrectApiEntry = {
  'content': {'id': 'jerusa', 'title': 'Jerusa Defende', 'thumbnail_url': ''},
  'progress': {
    'episode_id': 'ep1',
    'position_seconds': 2725,
    'duration_seconds': 180,
    'percent_complete': 100,
    'completed': false,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'auth_account_id': 'duration-test',
    });
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    ApiClient.instance.dio.httpClientAdapter = _StaleDurationAdapter();
  });

  test(
    '45:25 de 90:46 é metade, mesmo com API marcando 100% e três minutos',
    () {
      final entry = ProgressEntry.fromJson(
        _incorrectApiEntry,
        measuredDurationSeconds: 5446,
      );
      expect(entry.progressPercent, closeTo(0.5, 0.001));
      expect(entry.positionSeconds, 2725);
      expect(entry.completed, isFalse);
    },
  );

  test('sem medida local usa posição / duração da API antes do percentual', () {
    final data =
        jsonDecode(jsonEncode(_incorrectApiEntry)) as Map<String, dynamic>;
    (data['progress'] as Map)['duration_seconds'] = 5446;
    expect(ProgressEntry.fromJson(data).progressPercent, closeTo(0.5, 0.001));
  });

  test(
    'salvar no player alimenta o card com duração real persistida',
    () async {
      await PlayerRepository.instance.saveProgress(
        contentId: 'jerusa',
        playbackId: await PlayerRepository.instance.beginExplicitPlayback(
          'jerusa',
        ),
        episodeId: 'ep1',
        positionSeconds: 2725,
        durationSeconds: 5446,
        completed: false,
      );
      final entry =
          (await ProgressRepository.instance.getContinueWatching()).single;
      expect(entry.progressPercent, closeTo(0.5, 0.001));
      expect(entry.durationSeconds, 5446);
      expect(
        await PlaybackDurationStorage.read(
          canalId: null,
          contentId: 'jerusa',
          episodeId: 'ep1',
        ),
        5446,
      );
    },
  );

  test('duração medida não vaza para outro episódio ou canal', () async {
    await PlaybackDurationStorage.record(
      canalId: 'a',
      contentId: 'program',
      episodeId: 'ep1',
      seconds: 5446,
    );
    expect(
      await PlaybackDurationStorage.read(
        canalId: 'a',
        contentId: 'program',
        episodeId: 'ep2',
      ),
      isNull,
    );
    expect(
      await PlaybackDurationStorage.read(
        canalId: 'b',
        contentId: 'program',
        episodeId: 'ep1',
      ),
      isNull,
    );
  });

  testWidgets(
    'meio episódio preenche metade da faixa e preserva metade cinza',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              child: AnimatedProgressBar(
                value: 0.5,
                color: Colors.green,
                backgroundColor: Colors.grey,
              ),
            ),
          ),
        ),
      );
      final fill = find.descendant(
        of: find.byType(AnimatedProgressBar),
        matching: find.byType(LayoutBuilder),
      );
      expect(tester.getSize(fill).width, 100);
      expect(tester.getSize(find.byType(AnimatedProgressBar)).width, 200);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'filme, documentário e diferentes episódios salvam e exibem progresso curto',
    () async {
      final entries = <Map<String, dynamic>>[];
      for (final item in [
        (id: 'movie', episode: null, duration: 120, position: 30),
        (id: 'documentary', episode: null, duration: 180, position: 90),
        (id: 'series', episode: 'episode-a', duration: 2400, position: 120),
      ]) {
        await PlayerRepository.instance.saveProgress(
          contentId: item.id,
          playbackId: await PlayerRepository.instance.beginExplicitPlayback(
            item.id,
          ),
          episodeId: item.episode,
          positionSeconds: item.position,
          durationSeconds: item.duration,
          completed: false,
        );
        entries.add({
          'content': {'id': item.id, 'title': item.id, 'thumbnail_url': ''},
          'progress': {
            'episode_id': item.episode,
            'position_seconds': item.position,
            'percent_complete': 100,
            'completed': false,
          },
        });
      }
      ApiClient.instance.dio.httpClientAdapter = _StaleDurationAdapter(
        entries: entries,
      );
      final cards = await ProgressRepository.instance.getContinueWatching();
      expect(cards.map((card) => card.contentId), [
        'movie',
        'documentary',
        'series',
      ]);
      expect(cards.map((card) => card.progressPercent), [0.25, 0.5, 0.05]);
      expect(cards.every((card) => card.showProgress), isTrue);

      await PlayerRepository.instance.saveProgress(
        contentId: 'series',
        playbackId: await PlayerRepository.instance.beginExplicitPlayback(
          'series',
        ),
        episodeId: 'episode-b',
        positionSeconds: 60,
        durationSeconds: 1200,
        completed: false,
      );
      (entries.last['progress'] as Map).addAll(<String, Object?>{
        'episode_id': 'episode-b',
        'position_seconds': 60,
      });
      final updated =
          (await ProgressRepository.instance.getContinueWatching()).last;
      expect(updated.durationSeconds, 1200);
      expect(updated.progressPercent, 0.05);
      expect(updated.episodeId, 'episode-b');
    },
  );
}

class _StaleDurationAdapter implements HttpClientAdapter {
  _StaleDurationAdapter({this.entries});
  final List<Map<String, dynamic>>? entries;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode({
      'data': options.method == 'PUT'
          ? {
              'progress': {
                ...(options.data as Map),
                'revision': (options.data['base_revision'] as int) + 1,
              },
            }
          : options.path.startsWith('/progress/')
          ? {
              'progress': {
                'revision': 0,
                'position_seconds': 0,
                'completed': false,
              },
            }
          : entries ?? [_incorrectApiEntry],
    }),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
  @override
  void close({bool force = false}) {}
}
