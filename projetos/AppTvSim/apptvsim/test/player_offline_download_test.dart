import 'dart:async';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';
import 'package:apptvsim/features/player/presentation/pages/player_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_offline_downloads.dart';

class _Video extends VideoPlayerPlatform {
  final sources = <DataSource>[];
  int id = 0;
  @override
  Future<void> init() async {}
  @override
  Future<int> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    return ++id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final controller = StreamController<VideoEvent>.broadcast();
    scheduleMicrotask(
      () => controller.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(minutes: 18),
          size: const Size(854, 480),
        ),
      ),
    );
    return controller.stream;
  }

  @override
  Future<void> dispose(int playerId) async {}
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
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
  @override
  Future<void> setMixWithOthers(bool enabled) async {}
  @override
  Future<void> setAllowBackgroundPlayback(bool enabled) async {}
}

/// Simula o aparelho sem rede: toda requisição falha na conexão.
class _Offline implements HttpClientAdapter {
  final paths = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    paths.add(options.path);
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'sem rede',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Video video;
  late _Offline api;
  late FakeOfflineDownloads downloads;
  late OfflineDownloads original;

  setUp(() async {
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
    api = _Offline();
    ApiClient.instance.dio.httpClientAdapter = api;
    video = _Video();
    original = OfflineDownloads.instance;
    downloads = FakeOfflineDownloads();
    OfflineDownloads.instance = downloads;
  });
  tearDown(() => OfflineDownloads.instance = original);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final platform = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = video;
    addTearDown(() => VideoPlayerPlatform.instance = platform);
    await tester.pumpWidget(
      const MaterialApp(
        home: PlayerPage(contentId: 'program', episodeId: 'ep1'),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('sem rede, episódio baixado toca do arquivo local', (
    tester,
  ) async {
    downloads.localPaths['program:ep1'] = '/data/offline/x/index.m3u8';
    await open(tester);

    expect(video.sources, hasLength(1));
    expect(video.sources.single.sourceType, DataSourceType.file);
    expect(video.sources.single.uri, contains('/data/offline/x/index.m3u8'));
    expect(
      api.paths.where((path) => path.startsWith('/playback/')),
      isEmpty,
      reason: 'download completo não pede URL ao servidor',
    );
    expect(find.text('Não foi possível iniciar a reprodução.'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('sem rede e sem download continua pedindo nova tentativa', (
    tester,
  ) async {
    await open(tester);
    expect(video.sources, isEmpty);
    expect(find.text('Não foi possível iniciar a reprodução.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
