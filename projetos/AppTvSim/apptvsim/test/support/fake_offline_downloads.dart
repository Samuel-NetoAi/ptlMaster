import 'package:apptvsim/app/services/offline/offline_download.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';

/// Dublê do serviço de downloads para testes de widget: sem disco nem plugin.
/// Registra pedidos/remoções e expõe [setItems] para simular estados.
class FakeOfflineDownloads extends OfflineDownloads {
  FakeOfflineDownloads([List<OfflineDownload> items = const []])
    : _fake = List.of(items);

  List<OfflineDownload> _fake;
  final requests = <OfflineDownloadRequest>[];
  final removed = <String>[];
  final retried = <String>[];

  void setItems(List<OfflineDownload> items) {
    _fake = List.of(items);
    notifyListeners();
  }

  @override
  List<OfflineDownload> get items => List.unmodifiable(_fake);

  @override
  OfflineDownload? find(String contentId, String? episodeId) => _fake
      .where((item) => item.id == OfflineDownload.keyFor(contentId, episodeId))
      .firstOrNull;

  @override
  List<OfflineDownload> forContent(String contentId) =>
      _fake.where((item) => item.contentId == contentId).toList();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> reload() async {}

  @override
  Future<int> enqueue(List<OfflineDownloadRequest> requests) async {
    final fresh = requests
        .where((request) => find(request.contentId, request.episodeId) == null)
        .toList();
    this.requests.addAll(fresh);
    setItems([..._fake, for (final request in fresh) queued(request)]);
    return fresh.length;
  }

  @override
  Future<void> retry(OfflineDownload item) async => retried.add(item.id);

  @override
  Future<void> remove(Iterable<OfflineDownload> targets) async {
    final ids = targets.map((item) => item.id).toSet();
    removed.addAll(ids);
    setItems(_fake.where((item) => !ids.contains(item.id)).toList());
  }

  /// Caminhos locais simulados por `OfflineDownload.keyFor`.
  final localPaths = <String, String>{};

  @override
  Future<String?> localPlaylistPath(
    String contentId,
    String? episodeId,
  ) async => localPaths[OfflineDownload.keyFor(contentId, episodeId)];

  static OfflineDownload queued(
    OfflineDownloadRequest request, {
    OfflineDownloadState state = OfflineDownloadState.queued,
    int total = 0,
    int done = 0,
    int bytes = 0,
  }) => OfflineDownload(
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
    quality: '720p',
    state: state,
    createdAt: DateTime.utc(2026, 11, 17),
    totalSegments: total,
    completedSegments: done,
    bytes: bytes,
  );
}
