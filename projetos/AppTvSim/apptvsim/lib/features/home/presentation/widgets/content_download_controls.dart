import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/services/offline/offline_download.dart';
import '../../../../app/services/offline/offline_download_settings.dart';
import '../../../../app/services/offline/offline_downloads.dart';
import '../../../../app/widgets/app_bottom_sheet.dart';
import '../../data/models/content_detail.dart';
import '../providers/catalog_providers.dart';

/// Resumo do estado de download de um conjunto de episódios (ou do filme).
class DownloadSummary {
  const DownloadSummary({
    required this.total,
    required this.completed,
    required this.active,
    required this.failed,
    required this.progress,
  });

  final int total;
  final int completed;
  final int active;
  final int failed;

  /// Fração do conjunto já no disco, 0..1.
  final double progress;

  int get missing => total - completed - active;
  bool get allCompleted => total > 0 && completed == total;

  static DownloadSummary of(
    List<OfflineDownload> items,
    String contentId,
    List<String?> episodeIds,
  ) {
    var completed = 0, active = 0, failed = 0;
    var progress = 0.0;
    for (final id in episodeIds) {
      final item = items
          .where((item) => item.id == OfflineDownload.keyFor(contentId, id))
          .firstOrNull;
      if (item == null) continue;
      if (item.isCompleted) {
        completed++;
        progress += 1;
      } else if (item.isActive) {
        active++;
        progress += item.progress;
      } else {
        failed++;
      }
    }
    return DownloadSummary(
      total: episodeIds.length,
      completed: completed,
      active: active,
      failed: failed,
      progress: episodeIds.isEmpty ? 0 : progress / episodeIds.length,
    );
  }
}

/// Número exibido da temporada: o do catálogo ou a posição na lista.
int seasonDisplayNumber(ContentDetail content, ContentSeason season) =>
    season.number ?? (content.seasons.indexOf(season) + 1);

/// Texto do botão principal. Função pura para os testes de rótulo.
String downloadButtonLabel({
  required DownloadSummary summary,
  required bool isSeason,
  int? seasonNumber,
  String noun = 'filme',
}) {
  final subject = isSeason ? 'temporada $seasonNumber' : noun;
  final percent = (summary.progress * 100).floor();
  if (summary.allCompleted) {
    return isSeason
        ? 'Temporada $seasonNumber baixada'
        : '${noun[0].toUpperCase()}${noun.substring(1)} baixado';
  }
  if (summary.active > 0) return 'Baixando $subject · $percent%';
  if (summary.failed > 0) return 'Tentar baixar novamente';
  if (isSeason && summary.completed > 0) {
    return 'Baixar restantes da temporada $seasonNumber (${summary.missing})';
  }
  return isSeason ? 'Baixar temporada $seasonNumber' : 'Baixar $noun';
}

OfflineDownloadRequest _request(
  ContentDetail content, {
  ContentSeason? season,
  ContentEpisode? episode,
}) => OfflineDownloadRequest(
  contentId: content.id,
  contentTitle: content.title,
  contentType: content.type,
  posterUrl: content.thumbnailUrl,
  episodeId: episode?.id,
  episodeTitle: episode?.title,
  episodeNumber: episode?.number,
  seasonId: season?.id,
  seasonNumber: season == null ? null : seasonDisplayNumber(content, season),
  seasonTitle: season?.title,
  durationMinutes: episode?.durationMinutes ?? content.durationMinutes,
);

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

/// Painel de confirmação: só o título e as qualidades (com o tamanho de
/// cada uma). A escolha vira a preferência para os próximos downloads.
Future<bool> _confirmStart(
  BuildContext context, {
  required String title,
  required int minutes,
}) async {
  final initial = await OfflineDownloadSettings.instance.quality();
  if (!context.mounted) return false;
  final chosen = await showAppBottomSheet<String>(
    context,
    (sheetContext) =>
        _QualitySheet(title: title, minutes: minutes, initial: initial),
  );
  if (chosen == null) return false;
  await OfflineDownloadSettings.instance.setQuality(chosen);
  return true;
}

class _QualitySheet extends StatefulWidget {
  const _QualitySheet({
    required this.title,
    required this.minutes,
    required this.initial,
  });

  final String title;
  final int minutes;
  final String initial;

  @override
  State<_QualitySheet> createState() => _QualitySheetState();
}

class _QualitySheetState extends State<_QualitySheet> {
  late String _quality = widget.initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: Colors.white.withValues(alpha: 0.6),
    );
    return AppBottomSheetShell(
      key: const ValueKey('download-confirm-dialog'),
      header: Text(
        widget.title,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final quality in OfflineDownloadSettings.qualities)
            InkWell(
              key: ValueKey('download-quality-$quality'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _quality = quality),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      quality == _quality
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: quality == _quality
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.4),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(quality, style: theme.textTheme.titleMedium),
                    ),
                    if (widget.minutes > 0)
                      Text(
                        OfflineDownloadSettings.formatSize(
                          OfflineDownloadSettings.estimateMegabytes(
                            quality,
                            widget.minutes,
                          ),
                        ),
                        style: muted,
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('download-confirm-button'),
            onPressed: () => Navigator.of(context).pop(_quality),
            style: _whiteButton,
            child: const Text('Baixar'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

final _whiteButton = FilledButton.styleFrom(
  backgroundColor: Colors.white,
  foregroundColor: Colors.black,
  minimumSize: const Size.fromHeight(48),
  textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
);

Future<void> _start(
  BuildContext context,
  List<OfflineDownloadRequest> requests,
  String started,
) async {
  try {
    final count = await OfflineDownloads.instance.enqueue(requests);
    if (!context.mounted) return;
    _snack(
      context,
      count == 0 ? 'Esse conteúdo já está nos downloads.' : started,
    );
  } catch (_) {
    if (context.mounted) {
      _snack(context, 'Não foi possível iniciar o download. Tente novamente.');
    }
  }
}

Future<void> _confirmRemove(
  BuildContext context,
  List<OfflineDownload> items,
  String what,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Remover $what?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
          ),
          child: const Text('Remover'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await OfflineDownloads.instance.remove(items);
  if (context.mounted) _snack(context, 'Download removido.');
}

/// Botão principal do detalhe: temporada selecionada ou filme.
class ContentDownloadButton extends ConsumerWidget {
  const ContentDownloadButton({required this.content, this.season, super.key});

  final ContentDetail content;

  /// Temporada selecionada no seletor; null para filme/conteúdo avulso.
  final ContentSeason? season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(offlineDownloadsProvider);
    final season = this.season;
    final isSeason = season != null;
    if (isSeason && season.episodes.isEmpty) return const SizedBox.shrink();
    // Série sem temporada carregada não tem o que baixar como "filme".
    if (!isSeason && content.isSeriesLike) return const SizedBox.shrink();
    final noun = content.type == 'movie' ? 'filme' : 'conteúdo';
    final episodeIds = isSeason
        ? season.episodes.map((episode) => episode.id).toList()
        : const <String?>[null];
    final summary = DownloadSummary.of(items, content.id, episodeIds);
    final number = isSeason ? seasonDisplayNumber(content, season) : null;
    final related = [
      for (final id in episodeIds)
        ?OfflineDownloads.instance.find(content.id, id),
    ];

    Future<void> onPressed() async {
      if (summary.allCompleted) {
        await _confirmRemove(
          context,
          related,
          isSeason
              ? 'os downloads da temporada $number'
              : 'o download do $noun',
        );
        return;
      }
      if (summary.active > 0) {
        await _confirmRemove(
          context,
          related,
          isSeason
              ? 'e cancelar os downloads da temporada $number'
              : 'e cancelar o download',
        );
        return;
      }
      final pending = isSeason
          ? (season.episodes
                .where(
                  (episode) =>
                      OfflineDownloads.instance
                          .find(content.id, episode.id)
                          ?.isCompleted !=
                      true,
                )
                .toList()
              // Ordem linear: o episódio 1 baixa primeiro.
              ..sort((a, b) => a.number.compareTo(b.number)))
          : const <ContentEpisode>[];
      final minutes = isSeason
          ? pending.fold<int>(
              0,
              (sum, episode) => sum + episode.durationMinutes,
            )
          : content.durationMinutes ?? 0;
      final ok = await _confirmStart(
        context,
        title: isSeason ? 'Baixar temporada $number' : 'Baixar $noun',
        minutes: minutes,
      );
      if (!ok || !context.mounted) return;
      await _start(
        context,
        isSeason
            ? [
                for (final episode in pending)
                  _request(content, season: season, episode: episode),
              ]
            : [_request(content)],
        isSeason
            ? 'Download da temporada $number iniciado.'
            : 'Download do $noun iniciado.',
      );
    }

    final icon = summary.allCompleted
        ? Icons.download_done_rounded
        : summary.active > 0
        ? Icons.downloading_rounded
        : summary.failed > 0
        ? Icons.refresh_rounded
        : Icons.download_outlined;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('content-detail-download-action'),
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(
            downloadButtonLabel(
              summary: summary,
              isSeason: isSeason,
              seasonNumber: number,
              noun: noun,
            ),
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
            ),
          ),
        ),
        if (summary.active > 0) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            key: const ValueKey('content-detail-download-progress'),
            value: summary.progress,
            minHeight: 3,
            color: Colors.white,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(2),
          ),
        ],
      ],
    );
  }
}

/// Ícone de download de cada episódio, com progresso e ações.
class EpisodeDownloadButton extends ConsumerWidget {
  const EpisodeDownloadButton({
    required this.content,
    required this.season,
    required this.episode,
    super.key,
  });

  final ContentDetail content;
  final ContentSeason season;
  final ContentEpisode episode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(offlineDownloadsProvider);
    final item = OfflineDownloads.instance.find(content.id, episode.id);
    final cs = Theme.of(context).colorScheme;

    if (item != null && item.state == OfflineDownloadState.queued) {
      return IconButton(
        tooltip: 'Episódio ${episode.number} na fila',
        onPressed: () => _confirmRemove(context, [
          item,
        ], 'o episódio ${episode.number} da fila'),
        icon: Icon(
          Icons.schedule_rounded,
          color: Colors.white.withValues(alpha: 0.6),
        ),
      );
    }
    if (item != null && item.isActive) {
      return IconButton(
        tooltip: 'Baixando episódio ${episode.number}',
        onPressed: () => _confirmRemove(context, [
          item,
        ], 'e cancelar o download do episódio ${episode.number}'),
        icon: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            value: item.totalSegments == 0 ? null : item.progress,
            strokeWidth: 2.5,
            color: Colors.white,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
          ),
        ),
      );
    }
    if (item != null && item.isCompleted) {
      return IconButton(
        tooltip: 'Episódio ${episode.number} baixado',
        onPressed: () => _confirmRemove(context, [
          item,
        ], 'o download do episódio ${episode.number}'),
        icon: Icon(Icons.download_done_rounded, color: cs.primary),
      );
    }
    if (item != null) {
      return IconButton(
        tooltip: 'Tentar baixar episódio ${episode.number} novamente',
        onPressed: () => OfflineDownloads.instance.retry(item),
        icon: Icon(Icons.error_outline_rounded, color: cs.error),
      );
    }
    return IconButton(
      tooltip: 'Baixar episódio ${episode.number}',
      onPressed: () => _start(context, [
        _request(content, season: season, episode: episode),
      ], 'Baixando episódio ${episode.number}.'),
      icon: const Icon(Icons.download_outlined),
    );
  }
}
