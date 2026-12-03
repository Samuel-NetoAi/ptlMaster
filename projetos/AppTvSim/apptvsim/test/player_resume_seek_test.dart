import 'package:chewie/chewie.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/features/player/presentation/pages/player_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Video extends VideoPlayerPlatform {
  final seeks = <Duration>[];
  final events = <int, StreamController<VideoEvent>>{};
  final positions = <int, Duration>{};
  int id = 0;
  @override
  Future<void> init() async {}
  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    positions[++id] = Duration.zero;
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final controller = StreamController<VideoEvent>.broadcast();
    events[playerId] = controller;
    scheduleMicrotask(
      () => controller.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(hours: 1),
          size: const Size(1920, 1080),
        ),
      ),
    );
    return controller.stream;
  }

  @override
  Future<void> dispose(int playerId) async {
    unawaited(events[playerId]?.close());
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {
    seeks.add(position);
    positions[playerId] = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async => positions[playerId]!;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
  @override
  Future<void> setMixWithOthers(bool enabled) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool enabled) async {}
}

class _Api implements HttpClientAdapter {
  _Api({this.autoplay = false, this.catalog = false, this.failNext = false});
  final bool autoplay;
  final bool catalog;
  final bool failNext;
  final playbackPaths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    if (options.path.startsWith('/playback/')) {
      playbackPaths.add(options.path);
      if (failNext && options.path.contains('/ep3/')) {
        return ResponseBody.fromString('{}', 503);
      }
    }
    final data = catalog && options.path == '/content/program'
        ? {
            'id': 'program',
            'title': 'Programa',
            'type': 'series',
            'synopsis': '',
            'release_year': 2026,
            'is_premium': false,
            'seasons': [
              for (var n = 2; n <= 3; n++)
                {
                  'id': 'season$n',
                  'season_number': n,
                  'title': 'Temporada $n',
                  'release_year': 2026,
                  'episodes': [
                    {
                      'id': 'ep$n',
                      'number': 1,
                      'title': 'Episódio $n',
                      'synopsis': '',
                      'duration_minutes': 60,
                    },
                  ],
                },
            ],
          }
        : options.path == '/user/profile'
        ? {
            'id': 'A',
            'name': 'Conta A',
            'email': 'a@example.com',
            'subscription_status': 'active',
            'autoplay_enabled': autoplay,
          }
        : options.path.startsWith('/playback/')
        ? {
            'stream_url': 'https://media.test/video.m3u8',
            'expires_at': '2030-01-01T00:00:00Z',
          }
        : {'episode_id': 'ep2', 'position_seconds': 1210, 'completed': false};
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'player aberto em episódio salvo 20:10 envia seek 20:00 ao vídeo',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await AuthStorage.instance.saveTokens(
        accessToken: 'test',
        refreshToken: 'test',
        expiresIn: 3600,
        accountId: 'A',
        accountEmail: 'a@example.com',
        isAdmin: false,
      );
      ApiClient.init();
      ApiClient.instance.dio.interceptors.clear();
      ApiClient.instance.dio.httpClientAdapter = _Api();
      final original = VideoPlayerPlatform.instance;
      final video = _Video();
      VideoPlayerPlatform.instance = video;
      addTearDown(() => VideoPlayerPlatform.instance = original);
      await tester.pumpWidget(
        const MaterialApp(
          home: PlayerPage(contentId: 'program', episodeId: 'ep2'),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (video.seeks.isNotEmpty) break;
      }
      expect(video.seeks, contains(const Duration(minutes: 20)));
      expect(
        video.seeks,
        isNot(contains(const Duration(minutes: 20, seconds: 10))),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  for (final landscape in [false, true]) {
    testWidgets('retry após erro preserva 20:15 (paisagem: $landscape)', (
      tester,
    ) async {
      tester.view.physicalSize = landscape
          ? const Size(844, 390)
          : const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await AuthStorage.instance.saveTokens(
        accessToken: 'test',
        refreshToken: 'test',
        expiresIn: 3600,
        accountId: 'A',
        accountEmail: 'a@example.com',
        isAdmin: false,
      );
      ApiClient.init();
      ApiClient.instance.dio.interceptors.clear();
      ApiClient.instance.dio.httpClientAdapter = _Api();
      final original = VideoPlayerPlatform.instance;
      final video = _Video();
      VideoPlayerPlatform.instance = video;
      addTearDown(() => VideoPlayerPlatform.instance = original);
      await tester.pumpWidget(
        const MaterialApp(
          home: PlayerPage(contentId: 'program', episodeId: 'ep2'),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (video.seeks.isNotEmpty) break;
      }
      expect(video.seeks, contains(const Duration(minutes: 20)));
      expect(
        video.seeks,
        isNot(contains(const Duration(minutes: 20, seconds: 10))),
      );
      await tester.pump(const Duration(milliseconds: 400));
      final controller = tester
          .widget<Chewie>(find.byType(Chewie).first)
          .controller
          .videoPlayerController;
      video.positions[video.id] = const Duration(minutes: 20, seconds: 15);
      controller.value = controller.value.copyWith(
        position: const Duration(minutes: 20, seconds: 15),
      );
      video.events[video.id]!.addError(
        PlatformException(
          code: 'VideoError',
          message: 'fake decoder interruption',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Tentar novamente').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Tentar novamente').hitTestable());
      // O cancelamento do stream nativo conclui fora do relógio simulado.
      for (var i = 0; i < 80; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        if (video.id >= 2 &&
            video.seeks.last == const Duration(minutes: 20, seconds: 15)) {
          break;
        }
      }
      expect(video.id, 2);
      expect(video.seeks.last, const Duration(minutes: 20, seconds: 15));
      expect(find.text('Tentar novamente').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  for (final scenario in [
    (name: 'avança entre temporadas', enabled: true, last: false, fail: false),
    (name: 'desligado não avança', enabled: false, last: false, fail: false),
    (
      name: 'último episódio não reinicia',
      enabled: true,
      last: true,
      fail: false,
    ),
    (
      name: 'falha no próximo não repete requisições',
      enabled: true,
      last: false,
      fail: true,
    ),
  ]) {
    testWidgets('autoplay: ${scenario.name}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await AuthStorage.instance.saveTokens(
        accessToken: 'test',
        refreshToken: 'test',
        expiresIn: 3600,
        accountId: 'A',
        accountEmail: 'a@example.com',
        isAdmin: false,
      );
      ApiClient.init();
      ApiClient.instance.dio.interceptors.clear();
      final api = _Api(
        autoplay: scenario.enabled,
        catalog: true,
        failNext: scenario.fail,
      );
      ApiClient.instance.dio.httpClientAdapter = api;
      final original = VideoPlayerPlatform.instance;
      final video = _Video();
      VideoPlayerPlatform.instance = video;
      addTearDown(() => VideoPlayerPlatform.instance = original);
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            contentId: 'program',
            episodeId: scenario.last ? 'ep3' : 'ep2',
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }

      final controller = tester
          .widget<Chewie>(find.byType(Chewie, skipOffstage: false).first)
          .controller
          .videoPlayerController;
      // A marca de progresso concluído nos últimos 3 s não é término real.
      controller.value = controller.value.copyWith(
        position: const Duration(minutes: 59, seconds: 58),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.playbackPaths, hasLength(1));
      controller.value = controller.value.copyWith(
        position: const Duration(hours: 1),
        isPlaying: false,
        isCompleted: true,
      );
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      final shouldAdvance = scenario.enabled && !scenario.last;
      expect(api.playbackPaths, hasLength(shouldAdvance ? 2 : 1));
      if (shouldAdvance) {
        expect(api.playbackPaths.last, contains('/ep3/'));
      }
      if (shouldAdvance && !scenario.fail) {
        expect(video.id, 2);
        expect(video.positions[2], Duration.zero);
      }
      if (scenario.fail) {
        expect(
          find.text('Não foi possível abrir este episódio. Tente novamente.'),
          findsOneWidget,
        );
        controller.value = controller.value.copyWith(isCompleted: true);
        await tester.pump(const Duration(seconds: 1));
        expect(api.playbackPaths, hasLength(2));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
