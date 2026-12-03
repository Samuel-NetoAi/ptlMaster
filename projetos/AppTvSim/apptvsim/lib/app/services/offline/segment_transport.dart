import 'dart:async';

import 'package:background_downloader/background_downloader.dart';
import 'package:path_provider/path_provider.dart';

/// Um arquivo a baixar. [directory] é relativo à raiz offline do app.
class SegmentJob {
  const SegmentJob({
    required this.taskId,
    required this.url,
    required this.directory,
    required this.filename,
    required this.group,
    this.headers = const {},
  });

  final String taskId;
  final Uri url;
  final String directory;
  final String filename;
  final String group;
  final Map<String, String> headers;
}

enum SegmentOutcome { completed, failed }

class SegmentEvent {
  const SegmentEvent({
    required this.group,
    required this.taskId,
    required this.outcome,
    this.statusCode,
  });

  final String group;
  final String taskId;
  final SegmentOutcome outcome;
  final int? statusCode;
}

/// Camada de transferência. Abstraída para os testes não dependerem do
/// plugin nativo; os arquivos concluídos no disco são a fonte de verdade.
abstract class SegmentTransport {
  /// Diretório absoluto equivalente à raiz usada em [SegmentJob.directory].
  Future<String> rootPath();
  Future<void> start();
  Stream<SegmentEvent> get events;
  Future<void> enqueue(List<SegmentJob> jobs);
  Future<void> cancelGroup(String group);
  Future<int> pendingCount(String group);
  Future<void> setWifiOnly(bool value);
}

/// Usa a fila nativa do background_downloader: continua com o app em segundo
/// plano e respeita a exigência de Wi-Fi no nível do sistema.
class BackgroundSegmentTransport implements SegmentTransport {
  BackgroundSegmentTransport();

  static const _maxConcurrent = 4;
  final _events = StreamController<SegmentEvent>.broadcast();
  Future<void>? _started;

  @override
  Future<String> rootPath() async =>
      (await getApplicationSupportDirectory()).path;

  @override
  Stream<SegmentEvent> get events => _events.stream;

  @override
  Future<void> start() => _started ??= _start();

  Future<void> _start() async {
    final downloader = FileDownloader();
    await downloader.configure(
      globalConfig: [
        (Config.holdingQueue, (_maxConcurrent, _maxConcurrent, null)),
        // Arquivos grandes não devem passar pelo cache do Android.
        (Config.useCacheDir, Config.never),
        // Recusa enfileirar com menos de 500 MB livres.
        (Config.checkAvailableSpace, 500),
        // Serviço em primeiro plano: sem ele o Android corta a rede do app
        // ~40 s depois de ir para segundo plano (visto no emulador 17/11).
        (Config.runInForeground, true),
      ],
    );
    downloader.updates.listen((update) {
      if (update is! TaskStatusUpdate) return;
      // Cancelamento é sempre pedido pelo próprio app (remover/excluir
      // conta): não é falha e não deve gerar nova reação.
      final outcome = switch (update.status) {
        TaskStatus.complete => SegmentOutcome.completed,
        TaskStatus.failed || TaskStatus.notFound => SegmentOutcome.failed,
        _ => null,
      };
      if (outcome == null) return;
      _events.add(
        SegmentEvent(
          group: update.task.group,
          taskId: update.task.taskId,
          outcome: outcome,
          statusCode: update.responseStatusCode,
        ),
      );
    });
    await downloader.start(autoCleanDatabase: true);
  }

  /// Pede a permissão de notificação (Android 13+) uma vez, no primeiro
  /// download: a notificação é exigida pelo modo em primeiro plano.
  Future<void> _ensureNotificationPermission() async {
    try {
      final permissions = FileDownloader().permissions;
      final status = await permissions.status(PermissionType.notifications);
      if (status != PermissionStatus.granted) {
        await permissions.request(PermissionType.notifications);
      }
    } catch (_) {}
  }

  @override
  Future<void> enqueue(List<SegmentJob> jobs) async {
    await start();
    await _ensureNotificationPermission();
    final downloader = FileDownloader();
    for (final group in jobs.map((job) => job.group).toSet()) {
      // Uma notificação única para todos os downloads, com progresso.
      downloader.configureNotificationForGroup(
        group,
        running: const TaskNotification(
          'Baixando para assistir offline',
          '{numFinished} de {numTotal} partes',
        ),
        complete: const TaskNotification(
          'Download concluído',
          'Disponível em Perfil › Baixados',
        ),
        error: const TaskNotification(
          'Download interrompido',
          'Abra o app para continuar',
        ),
        progressBar: true,
        groupNotificationId: 'tvsim-offline-downloads',
      );
    }
    await downloader.enqueueAll([
      for (final job in jobs)
        DownloadTask(
          taskId: job.taskId,
          url: job.url.toString(),
          headers: job.headers,
          directory: job.directory,
          filename: job.filename,
          baseDirectory: BaseDirectory.applicationSupport,
          group: job.group,
          updates: Updates.status,
          retries: 3,
          // Prioridade 0 + notificação = UIDT no Android 14+ (sem limite de
          // tempo); allowPause retoma após queda de conexão.
          priority: 0,
          allowPause: true,
        ),
    ]);
  }

  @override
  Future<void> cancelGroup(String group) async {
    await start();
    await FileDownloader().cancelAll(group: group);
  }

  @override
  Future<int> pendingCount(String group) async {
    await start();
    return (await FileDownloader().allTasks(group: group)).length;
  }

  @override
  Future<void> setWifiOnly(bool value) async {
    await start();
    await FileDownloader().requireWiFi(
      value ? RequireWiFi.forAllTasks : RequireWiFi.forNoTasks,
    );
  }
}
