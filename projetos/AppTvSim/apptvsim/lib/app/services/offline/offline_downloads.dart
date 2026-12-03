import 'dart:async';
import '../active_account_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../../../features/canais/data/canal_store.dart';
import '../../../features/player/data/player_repository.dart';
import '../../network/api_config.dart';
import '../personal_data_storage.dart';
import '../serial_queue.dart';
import '../session_service.dart';
import 'hls_playlist.dart';
import 'offline_download.dart';
import 'offline_download_settings.dart';
import 'segment_transport.dart';

typedef OfflineSourceResolver =
    Future<Uri> Function(String contentId, String? episodeId, String quality);
typedef OfflinePlaylistFetcher = Future<String> Function(Uri url);

/// O que o usuário pediu para baixar: metadados guardados para uso offline.
class OfflineDownloadRequest {
  const OfflineDownloadRequest({
    required this.contentId,
    required this.contentTitle,
    required this.contentType,
    required this.posterUrl,
    this.episodeId,
    this.episodeTitle,
    this.episodeNumber,
    this.seasonId,
    this.seasonNumber,
    this.seasonTitle,
    this.durationMinutes,
  });

  final String contentId;
  final String contentTitle;
  final String contentType;
  final String posterUrl;
  final String? episodeId;
  final String? episodeTitle;
  final int? episodeNumber;
  final String? seasonId;
  final int? seasonNumber;
  final String? seasonTitle;
  final int? durationMinutes;
}

/// Downloads offline reais (B.3): baixa os segmentos HLS de uma qualidade e
/// grava uma playlist local reproduzível. Registros e arquivos ficam por
/// conta/API/canal; logout preserva, exclusão de conta apaga.
class OfflineDownloads extends ChangeNotifier {
  OfflineDownloads({
    SegmentTransport? transport,
    OfflineSourceResolver? resolveSource,
    OfflinePlaylistFetcher? fetchPlaylist,
    OfflineDownloadSettings? settings,
    this.settleDelay = const Duration(seconds: 3),
    this.settlePoll = const Duration(seconds: 10),
  }) : _transport = transport ?? BackgroundSegmentTransport(),
       _resolveSource = resolveSource ?? _defaultResolveSource,
       _fetchPlaylist = fetchPlaylist ?? _defaultFetchPlaylist,
       _settings = settings ?? OfflineDownloadSettings.instance;

  static OfflineDownloads _instance = OfflineDownloads();
  static OfflineDownloads get instance => _instance;
  @visibleForTesting
  static set instance(OfflineDownloads value) => _instance = value;

  static const _kind = 'offline_downloads';
  static const _playlist = 'index.m3u8';
  static const _pendingPlaylist = 'index.m3u8.pending';

  /// Espera após falha de segmento antes de conferir a fila do item.
  final Duration settleDelay;

  /// Intervalo de nova conferência enquanto a fila ainda tem tarefas.
  final Duration settlePoll;
  final SegmentTransport _transport;
  final OfflineSourceResolver _resolveSource;
  final OfflinePlaylistFetcher _fetchPlaylist;
  final OfflineDownloadSettings _settings;
  final _writes = SerialQueue();
  final _starting = <String>{};
  final _autoRetries = <String, int>{};
  final _settleTimers = <String, Timer>{};
  static const _maxAutoRetries = 2;
  StreamSubscription<SegmentEvent>? _events;
  AppLifecycleListener? _lifecycle;
  Timer? _flush;
  Future<void>? _initialized;

  String? _scope;
  List<OfflineDownload> _items = const [];

  List<OfflineDownload> get items => List.unmodifiable(_items);

  OfflineDownload? find(String contentId, String? episodeId) => _items
      .where((item) => item.id == OfflineDownload.keyFor(contentId, episodeId))
      .firstOrNull;

  List<OfflineDownload> forContent(String contentId) =>
      _items.where((item) => item.contentId == contentId).toList()..sort(
        (a, b) => ((a.seasonNumber ?? 0) - (b.seasonNumber ?? 0)) != 0
            ? (a.seasonNumber ?? 0) - (b.seasonNumber ?? 0)
            : (a.episodeNumber ?? 0) - (b.episodeNumber ?? 0),
      );

  Future<void> initialize() => _initialized ??= _initialize();

  Future<void> _initialize() async {
    await _transport.start();
    _events = _transport.events.listen(_onSegmentEvent);
    await _transport.setWifiOnly(await _settings.wifiOnly());
    _settings.addListener(_onSettingsChanged);
    SessionService.instance.addListener(_onScopeChanged);
    CanalStore.instance.addListener(_onScopeChanged);
    // Ao voltar ao app, retoma o que o sistema interrompeu.
    _lifecycle = AppLifecycleListener(onResume: _onScopeChanged);
    await reload();
  }

  void _onSettingsChanged() {
    unawaited(
      _settings.wifiOnly().then(_transport.setWifiOnly).catchError((_) {}),
    );
  }

  void _onScopeChanged() => unawaited(reload().catchError((_) {}));

  /// Recarrega os registros do escopo atual e retoma o que ficou pela metade.
  Future<void> reload() async {
    final revision = SessionService.instance.revision;
    final scope = SessionService.instance.isEnding
        ? null
        : await PersonalDataStorage.instance.fileScope();
    if (!SessionService.instance.isCurrent(revision) &&
        !SessionService.instance.isEnding) {
      return;
    }
    if (scope == null) {
      _scope = null;
      _items = const [];
      notifyListeners();
      return;
    }
    final raw = await PersonalDataStorage.instance.read(_kind);
    if (!SessionService.instance.isCurrent(revision)) return;
    _scope = scope;
    _items = raw
        .map(OfflineDownload.tryDecode)
        .whereType<OfflineDownload>()
        .toList();
    notifyListeners();
    for (final item in _items.where(
      (item) => item.state == OfflineDownloadState.downloading,
    )) {
      unawaited(_reconcile(item, scope).catchError((_) {}));
    }
    _pump(scope);
  }

  /// Agenda os pedidos ainda não baixados nem em andamento.
  Future<int> enqueue(List<OfflineDownloadRequest> requests) async {
    await initialize();
    final scope = _scope;
    if (scope == null) return 0;
    final quality = await _settings.quality();
    final created = <OfflineDownload>[];
    for (final request in requests) {
      final existing = find(request.contentId, request.episodeId);
      if (existing != null && existing.state != OfflineDownloadState.failed) {
        continue;
      }
      created.add(
        OfflineDownload(
          contentId: request.contentId,
          contentTitle: request.contentTitle,
          contentType: request.contentType,
          posterUrl: request.posterUrl,
          episodeId: request.episodeId,
          episodeTitle: request.episodeTitle,
          episodeNumber: request.episodeNumber,
          seasonId: request.seasonId,
          seasonNumber: request.seasonNumber,
          seasonTitle: request.seasonTitle,
          durationMinutes: request.durationMinutes,
          quality: existing?.quality ?? quality,
          state: OfflineDownloadState.queued,
          createdAt: DateTime.now().toUtc(),
        ),
      );
    }
    if (created.isEmpty) return 0;
    await _save(scope, (items) {
      final ids = created.map((item) => item.id).toSet();
      return [...items.where((item) => !ids.contains(item.id)), ...created];
    });
    return created.length;
  }

  Future<void> retry(OfflineDownload item) async {
    final scope = _scope;
    if (scope == null) return;
    _autoRetries.remove(item.id);
    // Volta para a fila: começa assim que o download atual terminar.
    await _replace(scope, item.copyWith(state: OfflineDownloadState.queued));
  }

  Future<void> remove(Iterable<OfflineDownload> targets) async {
    final scope = _scope;
    if (scope == null) return;
    final list = targets.toList();
    final root = await _transport.rootPath();
    for (final item in list) {
      await _transport.cancelGroup(_group(scope, item));
      final dir = Directory('$root/${_directory(scope, item)}');
      if (await dir.exists()) await dir.delete(recursive: true);
    }
    final ids = list.map((item) => item.id).toSet();
    await _save(
      scope,
      (items) => items.where((item) => !ids.contains(item.id)).toList(),
    );
  }

  /// Caminho da playlist local, apenas se o download estiver completo.
  Future<String?> localPlaylistPath(String contentId, String? episodeId) async {
    final scope = _scope;
    final item = find(contentId, episodeId);
    if (scope == null || item == null || !item.isCompleted) return null;
    final root = await _transport.rootPath();
    final file = File('$root/${_directory(scope, item)}/$_playlist');
    return await file.exists() ? file.path : null;
  }

  Future<void> _deleteTree(Directory dir) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is Directory) {
        final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (RegExp(r'^[a-f0-9]{24}$').hasMatch(name)) {
          await _transport.cancelGroup('offline_$name');
        }
      }
    }
    await dir.delete(recursive: true);
  }

  Future<void> deleteProfileFiles(String profileId) async {
    final account = await PersonalDataStorage.instance
        .currentAccountFileScope();
    if (account == null) return;
    final suffix = '_p${sha256.convert(utf8.encode(profileId))}';
    await _deleteTree(
      Directory(
        '${await _transport.rootPath()}/offline/$account/profiles/$suffix',
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    for (final key
        in prefs
            .getKeys()
            .where(
              (key) => key.startsWith('personal_data_v1_$account${suffix}_'),
            )
            .toList()) {
      await prefs.remove(key);
    }
    if (await ActiveAccountProfile.id() == profileId) {
      _scope = null;
      _items = const [];
      notifyListeners();
    }
  }

  /// Exclusão de conta: cancela e apaga todos os arquivos da conta atual.
  Future<void> deleteCurrentAccountFiles() async {
    final account = await PersonalDataStorage.instance
        .currentAccountFileScope();
    if (account == null) return;
    final scope = _scope;
    if (scope != null) {
      for (final item in _items) {
        await _transport.cancelGroup(_group(scope, item));
      }
    }
    final dir = Directory('${await _transport.rootPath()}/offline/$account');
    await _deleteTree(dir);
    _items = const [];
    notifyListeners();
  }

  // ─── Execução ─────────────────────────────────────────────────────────

  /// Um item por vez, na ordem em que foi pedido: o episódio 1 termina antes
  /// de o 2 começar. Chamado a cada mudança de estado.
  void _pump(String scope) {
    if (_scope != scope || _starting.isNotEmpty) return;
    if (_items.any((item) => item.state == OfflineDownloadState.downloading)) {
      return;
    }
    final next = _items
        .where((item) => item.state == OfflineDownloadState.queued)
        .firstOrNull;
    if (next != null) unawaited(_begin(next, scope).catchError((_) {}));
  }

  Future<void> _begin(OfflineDownload item, String scope) async {
    if (!_starting.add(item.id)) return;
    try {
      final root = await _transport.rootPath();
      final directory = _directory(scope, item);
      final dir = Directory('$root/$directory');
      await dir.create(recursive: true);

      var url = await _resolveSource(
        item.contentId,
        item.episodeId,
        item.quality,
      );
      var text = await _fetchPlaylist(url);
      if (HlsPlaylist.isMaster(text)) {
        url = HlsPlaylist.selectVariant(text, url, item.quality);
        text = await _fetchPlaylist(url);
      }
      final media = HlsPlaylist.parseMedia(text, url);
      await File(
        '${dir.path}/$_pendingPlaylist',
      ).writeAsString(media.localText);

      final group = _group(scope, item);
      final missing = <SegmentJob>[];
      for (var index = 0; index < media.segmentUrls.length; index++) {
        final name = HlsMediaPlaylist.segmentFileName(index);
        if (await File('${dir.path}/$name').exists()) continue;
        missing.add(
          SegmentJob(
            taskId: '$group-$index',
            url: media.segmentUrls[index],
            directory: directory,
            filename: name,
            group: group,
            headers: ApiConfig.videoRequestHeaders,
          ),
        );
      }
      final total = media.segmentUrls.length;
      if (_scope != scope) return;
      await _replace(
        scope,
        item.copyWith(
          state: OfflineDownloadState.downloading,
          totalSegments: total,
          completedSegments: total - missing.length,
        ),
      );
      if (missing.isEmpty) {
        await _finalize(item.id, scope);
      } else {
        await _transport.enqueue(missing);
      }
    } catch (_) {
      if (_scope == scope) {
        final current = find(item.contentId, item.episodeId) ?? item;
        await _replace(
          scope,
          current.copyWith(state: OfflineDownloadState.failed),
        );
      }
    } finally {
      _starting.remove(item.id);
      _pump(_scope ?? scope);
    }
  }

  Future<void> _reconcile(OfflineDownload item, String scope) async {
    final root = await _transport.rootPath();
    final dir = Directory('$root/${_directory(scope, item)}');
    final done = await _countSegments(dir);
    if (item.totalSegments > 0 &&
        done >= item.totalSegments &&
        await File('${dir.path}/$_pendingPlaylist').exists()) {
      await _finalize(item.id, scope);
      return;
    }
    if (await _transport.pendingCount(_group(scope, item)) == 0) {
      // Nada na fila nativa (app encerrado, token expirado, etc.): resolve
      // de novo e enfileira só o que falta.
      await _begin(item, scope);
    } else if (done != item.completedSegments && _scope == scope) {
      await _replace(scope, item.copyWith(completedSegments: done));
    }
  }

  void _onSegmentEvent(SegmentEvent event) {
    final scope = _scope;
    if (scope == null) return;
    final index = _items.indexWhere(
      (item) => _group(scope, item) == event.group,
    );
    if (index < 0) return; // outra conta/canal: reconciliado ao voltar.
    final item = _items[index];
    if (!item.isActive) return;
    if (event.outcome == SegmentOutcome.failed) {
      // Um segmento que esgotou as tentativas não derruba os demais: espera a
      // fila esvaziar e então completa o que faltar com token novo.
      _scheduleSettle(item.id, scope);
      return;
    }
    final updated = item.copyWith(
      completedSegments: item.completedSegments + 1,
    );
    _items = [..._items]..[index] = updated;
    notifyListeners();
    if (updated.totalSegments > 0 &&
        updated.completedSegments >= updated.totalSegments) {
      unawaited(_finalize(item.id, scope).catchError((_) {}));
    } else {
      _flush ??= Timer(const Duration(seconds: 2), () {
        _flush = null;
        if (_scope == scope) unawaited(_persist(scope).catchError((_) {}));
      });
    }
  }

  void _scheduleSettle(String id, String scope, {Duration? delay}) {
    _settleTimers[id]?.cancel();
    _settleTimers[id] = Timer(delay ?? settleDelay, () {
      _settleTimers.remove(id);
      unawaited(_settle(id, scope).catchError((_) {}));
    });
  }

  /// Fila do item vazia: conclui, completa o que falta (até
  /// [_maxAutoRetries] vezes, com token novo) ou marca falha.
  Future<void> _settle(String id, String scope) async {
    if (_scope != scope) return;
    final item = _items.where((item) => item.id == id).firstOrNull;
    if (item == null || !item.isActive) return;
    if (await _transport.pendingCount(_group(scope, item)) > 0) {
      _scheduleSettle(id, scope, delay: settlePoll);
      return;
    }
    final root = await _transport.rootPath();
    final done = await _countSegments(
      Directory('$root/${_directory(scope, item)}'),
    );
    if (item.totalSegments > 0 && done >= item.totalSegments) {
      await _finalize(id, scope);
      return;
    }
    final attempts = _autoRetries[id] ?? 0;
    if (attempts < _maxAutoRetries) {
      _autoRetries[id] = attempts + 1;
      await _begin(item, scope);
      return;
    }
    await _replace(
      scope,
      item.copyWith(
        state: OfflineDownloadState.failed,
        completedSegments: done,
      ),
    );
  }

  Future<void> _finalize(String id, String scope, {int attempt = 0}) async {
    final item = _items.where((item) => item.id == id).firstOrNull;
    if (item == null || item.isCompleted) return;
    final root = await _transport.rootPath();
    final dir = Directory('$root/${_directory(scope, item)}');
    final count = await _countSegments(dir);
    if (count < item.totalSegments) {
      // Contagem de eventos adiantada em relação ao disco: confere de novo
      // em instantes; depois disso, a reconciliação ao reabrir resolve.
      if (attempt < 3) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (_scope == scope) await _finalize(id, scope, attempt: attempt + 1);
      }
      return;
    }
    final pending = File('${dir.path}/$_pendingPlaylist');
    if (await pending.exists()) {
      await pending.rename('${dir.path}/$_playlist');
    }
    var bytes = 0;
    await for (final entry in dir.list()) {
      if (entry is File) bytes += await entry.length();
    }
    if (_scope != scope) return;
    await _replace(
      scope,
      item.copyWith(
        state: OfflineDownloadState.completed,
        completedSegments: item.totalSegments,
        bytes: bytes,
      ),
    );
  }

  // ─── Persistência ─────────────────────────────────────────────────────

  Future<void> _replace(String scope, OfflineDownload updated) => _save(
    scope,
    (items) => [
      for (final item in items) item.id == updated.id ? updated : item,
    ],
  );

  Future<void> _persist(String scope) => _save(scope, (items) => items);

  Future<void> _save(
    String scope,
    List<OfflineDownload> Function(List<OfflineDownload>) change,
  ) => _writes.run(() async {
    if (_scope != scope) return;
    _items = change(_items);
    notifyListeners();
    final encoded = _items.map((item) => item.encode()).toList();
    await PersonalDataStorage.instance.update(_kind, (_) => encoded);
    _pump(scope);
  });

  // ─── Caminhos ─────────────────────────────────────────────────────────

  static String _itemHash(String scope, OfflineDownload item) => sha256
      .convert(utf8.encode('$scope|${item.id}'))
      .toString()
      .substring(0, 24);

  static String _group(String scope, OfflineDownload item) =>
      'offline_${_itemHash(scope, item)}';

  static String _directory(String scope, OfflineDownload item) =>
      'offline/$scope/${_itemHash(scope, item)}';

  static Future<int> _countSegments(Directory dir) async {
    if (!await dir.exists()) return 0;
    var count = 0;
    await for (final entry in dir.list()) {
      if (entry is File && entry.path.endsWith('.ts')) count++;
    }
    return count;
  }

  static Future<Uri> _defaultResolveSource(
    String contentId,
    String? episodeId,
    String quality,
  ) async {
    final source = await PlayerRepository.instance.getPlaybackSource(
      contentId,
      episodeId: episodeId,
      quality: quality,
    );
    return Uri.parse(source.streamUrl);
  }

  static final _playlistDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      responseType: ResponseType.plain,
      headers: ApiConfig.videoRequestHeaders,
    ),
  );

  static Future<String> _defaultFetchPlaylist(Uri url) async {
    final response = await _playlistDio.getUri<String>(url);
    return response.data ?? '';
  }

  @override
  void dispose() {
    _events?.cancel();
    _flush?.cancel();
    _lifecycle?.dispose();
    for (final timer in _settleTimers.values) {
      timer.cancel();
    }
    _settings.removeListener(_onSettingsChanged);
    SessionService.instance.removeListener(_onScopeChanged);
    CanalStore.instance.removeListener(_onScopeChanged);
    super.dispose();
  }
}
