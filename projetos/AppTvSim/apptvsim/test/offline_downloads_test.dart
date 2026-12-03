import 'dart:async';
import 'dart:io';

import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/offline/hls_playlist.dart';
import 'package:apptvsim/app/services/offline/offline_download.dart';
import 'package:apptvsim/app/services/offline/offline_download_settings.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';
import 'package:apptvsim/app/services/offline/segment_transport.dart';
import 'package:apptvsim/app/services/personal_data_storage.dart';
import 'package:apptvsim/features/auth/data/launcher_profile_store.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const canal = Canal(
  id: 'primary-id',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: '',
  headerLogoUrl: null,
  color: '#111111',
  tagline: null,
  displayOrder: 1,
);

Future<void> login(String id) async {
  await AuthStorage.instance.saveTokens(
    accessToken: 'access-$id',
    refreshToken: 'refresh-$id',
    expiresIn: 3600,
    isAdmin: false,
    accountId: id,
    accountEmail: '$id@example.com',
  );
  await LauncherProfileStore.instance.beginAuthenticatedSession(
    '$id@example.com',
  );
  await CanalStore.instance.select(canal);
}

const master =
    '#EXTM3U\n'
    '#EXT-X-STREAM-INF:BANDWIDTH=5640800,RESOLUTION=1920x1080\n1080p/index.m3u8\n'
    '#EXT-X-STREAM-INF:BANDWIDTH=3220800,RESOLUTION=1280x720\n720p/index.m3u8\n'
    '#EXT-X-STREAM-INF:BANDWIDTH=1645600,RESOLUTION=854x480\n480p/index.m3u8\n';

String media(int segments) {
  final buffer = StringBuffer(
    '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:6\n'
    '#EXT-X-PLAYLIST-TYPE:VOD\n',
  );
  for (var i = 0; i < segments; i++) {
    buffer.write('#EXTINF:6.0,\nseg_${i.toString().padLeft(4, '0')}.ts\n');
  }
  buffer.write('#EXT-X-ENDLIST\n');
  return buffer.toString();
}

class FakeTransport implements SegmentTransport {
  FakeTransport(this.root);
  final String root;
  final _events = StreamController<SegmentEvent>.broadcast();
  final queued = <SegmentJob>[];
  bool? wifiOnly;

  @override
  Future<String> rootPath() async => root;
  @override
  Future<void> start() async {}
  @override
  Stream<SegmentEvent> get events => _events.stream;
  @override
  Future<void> enqueue(List<SegmentJob> jobs) async => queued.addAll(jobs);
  @override
  Future<void> cancelGroup(String group) async =>
      queued.removeWhere((job) => job.group == group);
  @override
  Future<int> pendingCount(String group) async =>
      queued.where((job) => job.group == group).length;
  @override
  Future<void> setWifiOnly(bool value) async => wifiOnly = value;

  /// Simula o plugin: grava o arquivo e só então avisa a conclusão.
  Future<void> completeNext([int count = 1]) async {
    for (var i = 0; i < count && queued.isNotEmpty; i++) {
      final job = queued.removeAt(0);
      final file = File('$root/${job.directory}/${job.filename}');
      await file.create(recursive: true);
      await file.writeAsBytes(List.filled(188, 0x47));
      _events.add(
        SegmentEvent(
          group: job.group,
          taskId: job.taskId,
          outcome: SegmentOutcome.completed,
        ),
      );
      await pump();
    }
  }

  /// Simula tarefa que esgotou as tentativas: sai da fila sem arquivo.
  Future<void> failNext() async {
    final job = queued.removeAt(0);
    _events.add(
      SegmentEvent(
        group: job.group,
        taskId: job.taskId,
        outcome: SegmentOutcome.failed,
        statusCode: 404,
      ),
    );
    await pump();
  }
}

Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 5));

Future<void> until(bool Function() condition) async {
  for (var i = 0; i < 400 && !condition(); i++) {
    await pump();
  }
  expect(condition(), isTrue);
}

OfflineDownloadRequest episode(int number, {String content = 'serie-1'}) =>
    OfflineDownloadRequest(
      contentId: content,
      contentTitle: 'Série',
      contentType: 'series',
      posterUrl: 'https://img/poster.jpg',
      episodeId: 'ep-$number',
      episodeTitle: 'Episódio $number',
      episodeNumber: number,
      seasonId: 's1',
      seasonNumber: 1,
      seasonTitle: 'Temporada 1',
      durationMinutes: 10,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late FakeTransport transport;
  late List<String> resolved;
  late OfflineDownloads downloads;
  var segments = 3;

  OfflineDownloads build() => OfflineDownloads(
    transport: transport,
    settleDelay: const Duration(milliseconds: 20),
    settlePoll: const Duration(milliseconds: 20),
    settings: OfflineDownloadSettings.instance,
    resolveSource: (contentId, episodeId, quality) async {
      resolved.add('$contentId/$episodeId/$quality');
      return Uri.parse(
        'https://player.test/hls/$episodeId/master.m3u8?token=t',
      );
    },
    fetchPlaylist: (url) async =>
        url.path.endsWith('master.m3u8') ? master : media(segments),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await CanalStore.instance.clear();
    await PersonalDataStorage.instance.initializeLegacyOwner();
    root = await Directory.systemTemp.createTemp('offline_test');
    transport = FakeTransport(root.path);
    resolved = [];
    segments = 3;
    await login('a');
    downloads = build();
    await downloads.initialize();
  });

  tearDown(() async {
    downloads.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  group('HlsPlaylist', () {
    test('escolhe variante pelo lado menor e cai na menor sem match', () {
      final base = Uri.parse('https://p/hls/x/master.m3u8?token=t');
      expect(
        HlsPlaylist.selectVariant(master, base, '720p').toString(),
        'https://p/hls/x/720p/index.m3u8?token=t',
      );
      expect(
        HlsPlaylist.selectVariant(master, base, '360p').path,
        '/hls/x/480p/index.m3u8',
      );
      const vertical =
          '#EXTM3U\n#EXT-X-STREAM-INF:RESOLUTION=1080x1920\nhi.m3u8\n'
          '#EXT-X-STREAM-INF:RESOLUTION=720x1280\nmid.m3u8\n';
      expect(
        HlsPlaylist.selectVariant(vertical, base, '1080p').path,
        '/hls/x/hi.m3u8',
      );
    });

    test(
      'playlist de mídia vira playlist local com assinatura nos segmentos',
      () {
        final parsed = HlsPlaylist.parseMedia(
          media(2),
          Uri.parse('https://p/hls/x/720p/index.m3u8?token=t'),
        );
        expect(parsed.segmentUrls.map((uri) => uri.toString()), [
          'https://p/hls/x/720p/seg_0000.ts?token=t',
          'https://p/hls/x/720p/seg_0001.ts?token=t',
        ]);
        expect(parsed.localText, contains('seg_00000.ts'));
        expect(parsed.localText, contains('#EXT-X-ENDLIST'));
        expect(parsed.localText, isNot(contains('token')));
      },
    );

    test('recusa criptografia, fMP4 e ao vivo', () {
      final url = Uri.parse('https://p/x.m3u8');
      expect(
        () => HlsPlaylist.parseMedia(
          '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k"\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n',
          url,
        ),
        throwsA(isA<HlsFormatException>()),
      );
      expect(
        () => HlsPlaylist.parseMedia(
          '#EXTM3U\n#EXT-X-MAP:URI="i.mp4"\n#EXTINF:6,\na.m4s\n#EXT-X-ENDLIST\n',
          url,
        ),
        throwsA(isA<HlsFormatException>()),
      );
      expect(
        () => HlsPlaylist.parseMedia('#EXTM3U\n#EXTINF:6,\na.ts\n', url),
        throwsA(isA<HlsFormatException>()),
      );
    });
  });

  test(
    'temporada baixa na qualidade padrão 720p e fica reproduzível',
    () async {
      expect(await downloads.enqueue([episode(1), episode(2)]), 2);
      // Um episódio por vez, na ordem: o 2 espera o 1 terminar.
      await until(() => transport.queued.length == 3);
      expect(resolved, ['serie-1/ep-1/720p']);
      expect(
        downloads.find('serie-1', 'ep-2')!.state,
        OfflineDownloadState.queued,
      );
      expect(
        transport.queued.first.url.toString(),
        'https://player.test/hls/ep-1/720p/seg_0000.ts?token=t',
      );
      expect(transport.queued.first.headers['Referer'], isNotNull);
      expect(transport.wifiOnly, isTrue);

      await transport.completeNext(3);
      await until(() => transport.queued.length == 3);
      expect(resolved, ['serie-1/ep-1/720p', 'serie-1/ep-2/720p']);
      expect(downloads.find('serie-1', 'ep-1')!.isCompleted, isTrue);
      await transport.completeNext(3);
      await until(() => downloads.items.every((item) => item.isCompleted));
      final path = await downloads.localPlaylistPath('serie-1', 'ep-1');
      expect(path, isNotNull);
      expect(await File(path!).readAsString(), contains('seg_00002.ts'));
      expect(downloads.find('serie-1', 'ep-1')!.bytes, greaterThan(0));
    },
  );

  test('qualidade e Wi-Fi seguem a preferência do aparelho', () async {
    await OfflineDownloadSettings.instance.setQuality('480p');
    await OfflineDownloadSettings.instance.setWifiOnly(false);
    await until(() => transport.wifiOnly == false);
    await downloads.enqueue([episode(1)]);
    await until(() => resolved.isNotEmpty);
    expect(resolved.single, endsWith('/480p'));
    await OfflineDownloadSettings.instance.setQuality('720p');
    await OfflineDownloadSettings.instance.setWifiOnly(true);
  });

  test('pedido repetido não duplica download ativo nem concluído', () async {
    await downloads.enqueue([episode(1)]);
    await until(() => transport.queued.length == 3);
    expect(await downloads.enqueue([episode(1), episode(2)]), 1);
    await transport.completeNext(3);
    await until(() => transport.queued.length == 3);
    await transport.completeNext(3);
    await until(() => downloads.items.every((item) => item.isCompleted));
    expect(await downloads.enqueue([episode(1), episode(2)]), 0);
  });

  test('app encerrado no meio: reabrir baixa só o que falta', () async {
    segments = 4;
    await downloads.enqueue([episode(1)]);
    await until(() => transport.queued.length == 4);
    await transport.completeNext(2);
    // Processo morto: fila nativa perdida, registro e arquivos preservados.
    downloads.dispose();
    transport.queued.clear();
    downloads = build();
    await downloads.initialize();
    await until(() => transport.queued.length == 2);
    expect(transport.queued.map((job) => job.filename), [
      'seg_00002.ts',
      'seg_00003.ts',
    ]);
    expect(resolved.length, 2, reason: 'token renovado ao retomar');
    await transport.completeNext(2);
    await until(() => downloads.find('serie-1', 'ep-1')!.isCompleted);
  });

  test(
    'falha isolada não derruba o resto e é completada com token novo',
    () async {
      segments = 4;
      await downloads.enqueue([episode(1)]);
      await until(() => transport.queued.length == 4);
      await transport.completeNext();
      await transport.failNext();
      // Os demais seguem na fila: nada foi cancelado.
      expect(transport.queued.length, 2);
      expect(downloads.find('serie-1', 'ep-1')!.isActive, isTrue);
      await transport.completeNext(2);
      // Fila vazia com 1 faltando: resolve de novo e baixa só ele.
      await until(() => transport.queued.length == 1);
      expect(transport.queued.single.filename, 'seg_00001.ts');
      expect(resolved.length, 2);
      await transport.completeNext();
      await until(() => downloads.find('serie-1', 'ep-1')!.isCompleted);
    },
  );

  test(
    'falha persistente desiste após 2 tentativas; tentar de novo conclui',
    () async {
      await downloads.enqueue([episode(1)]);
      await until(() => transport.queued.length == 3);
      await transport.completeNext(2);
      for (var attempt = 0; attempt < 3; attempt++) {
        await until(() => transport.queued.length == 1);
        await transport.failNext();
      }
      await until(
        () =>
            downloads.find('serie-1', 'ep-1')!.state ==
            OfflineDownloadState.failed,
      );
      expect(resolved.length, 3, reason: 'original + 2 automáticas');
      expect(await downloads.localPlaylistPath('serie-1', 'ep-1'), isNull);

      await downloads.retry(downloads.find('serie-1', 'ep-1')!);
      await until(() => transport.queued.length == 1);
      await transport.completeNext();
      await until(() => downloads.find('serie-1', 'ep-1')!.isCompleted);
    },
  );

  test('mídia indisponível ou formato inválido falha sem arquivo', () async {
    downloads.dispose();
    downloads = OfflineDownloads(
      transport: transport,
      settleDelay: const Duration(milliseconds: 20),
      settlePoll: const Duration(milliseconds: 20),
      resolveSource: (_, _, _) async => throw StateError('503'),
      fetchPlaylist: (_) async => '',
    );
    await downloads.initialize();
    await downloads.enqueue([episode(1)]);
    await until(
      () =>
          downloads.find('serie-1', 'ep-1')?.state ==
          OfflineDownloadState.failed,
    );
    expect(transport.queued, isEmpty);
  });

  test('remover cancela a fila e apaga os arquivos', () async {
    await downloads.enqueue([episode(1)]);
    await until(() => transport.queued.length == 3);
    await transport.completeNext();
    final item = downloads.find('serie-1', 'ep-1')!;
    await downloads.remove([item]);
    expect(downloads.items, isEmpty);
    expect(transport.queued, isEmpty);
    final files = await root
        .list(recursive: true)
        .where((entry) => entry is File)
        .toList();
    expect(files, isEmpty);
  });

  test('conta B não vê downloads de A; voltar para A preserva', () async {
    await downloads.enqueue([episode(1)]);
    await until(() => transport.queued.length == 3);
    await transport.completeNext(3);
    await until(() => downloads.find('serie-1', 'ep-1')!.isCompleted);

    await login('b');
    await downloads.reload();
    expect(downloads.items, isEmpty);
    expect(await downloads.localPlaylistPath('serie-1', 'ep-1'), isNull);

    await login('a');
    await downloads.reload();
    expect(downloads.find('serie-1', 'ep-1')!.isCompleted, isTrue);
    expect(await downloads.localPlaylistPath('serie-1', 'ep-1'), isNotNull);
  });

  test('exclusão de conta apaga só os arquivos dessa conta', () async {
    await downloads.enqueue([episode(1)]);
    await until(() => transport.queued.length == 3);
    await transport.completeNext(3);
    await until(() => downloads.find('serie-1', 'ep-1')!.isCompleted);
    await login('b');
    await downloads.reload();
    await downloads.enqueue([episode(2)]);
    await until(() => transport.queued.length == 3);
    await transport.completeNext(3);
    await until(() => downloads.find('serie-1', 'ep-2')!.isCompleted);

    await downloads.deleteCurrentAccountFiles();
    expect(downloads.items, isEmpty);

    await login('a');
    await downloads.reload();
    expect(await downloads.localPlaylistPath('serie-1', 'ep-1'), isNotNull);
  });
}
