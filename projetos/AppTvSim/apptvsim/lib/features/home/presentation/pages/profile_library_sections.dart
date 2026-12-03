part of 'watchlist_page.dart';

/// Acervo da aba Perfil (layout novo): Continuar assistindo em cards largos,
/// favoritos, Shorts, [publications] e Baixados só quando houver download.
class ProfileLibraryOverview extends ConsumerStatefulWidget {
  const ProfileLibraryOverview({
    super.key,
    this.dataSource = tvSimLibraryDataSource,
    this.horizontalPadding = 18,
    this.publications,
  });

  final LibraryDataSource dataSource;
  final double horizontalPadding;
  final Widget? publications;

  @override
  ConsumerState<ProfileLibraryOverview> createState() =>
      _ProfileLibraryOverviewState();
}

class _ProfileLibraryOverviewState
    extends ConsumerState<ProfileLibraryOverview> {
  void _openContent(String contentId) {
    if (!widget.dataSource.supportsContentNavigation) {
      _unavailable('Este conteúdo');
      return;
    }
    context.push('${ContentDetailPage.routeName}/$contentId');
  }

  void _openDownloadedEpisodes(ContentCard card) {
    if (!widget.dataSource.supportsDownloadedEpisodes) {
      _unavailable('Os episódios baixados');
      return;
    }
    showAppBottomSheet(context, (_) => _DownloadedEpisodesSheet(card: card));
  }

  void _unavailable(String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$feature estará disponível neste canal em breve.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget.dataSource.watch(ref);
    final padding = widget.horizontalPadding;
    final hasDownloads = sections.downloads.value?.isNotEmpty ?? false;
    final publications = widget.publications;
    return Column(
      key: const ValueKey('profile-library-overview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Continuar assistindo', horizontalPadding: padding),
        _WideContinueShelf(
          entries: sections.continueWatching,
          supportsPlayback: widget.dataSource.supportsContentNavigation,
          onOpenContent: _openContent,
          horizontalPadding: padding,
        ),
        const SizedBox(height: 28),
        _SectionTitle('Conteúdos favoritos', horizontalPadding: padding),
        _FavoritesCoverflow(
          watchlist: sections.favorites,
          onOpenContent: _openContent,
          horizontalPadding: padding,
        ),
        const SizedBox(height: 28),
        _SectionTitle('Shorts favoritos', horizontalPadding: padding),
        _FavoriteShortsShelf(
          items: sections.favoriteShorts,
          horizontalPadding: padding,
        ),
        if (publications != null) ...[
          const SizedBox(height: 28),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: padding),
            child: publications,
          ),
        ],
        // Fora do caminho quando vazio; com downloads, é o acesso offline.
        if (hasDownloads) ...[
          const SizedBox(height: 28),
          _SectionTitle('Baixados', horizontalPadding: padding),
          _DownloadsCoverflow(
            downloads: sections.downloads,
            onOpenEpisodes: _openDownloadedEpisodes,
            horizontalPadding: padding,
          ),
        ],
      ],
    );
  }
}

/// Baixados com a lista de episódios ao tocar (página Downloads).
class DownloadsLibrarySection extends ConsumerWidget {
  const DownloadsLibrarySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      key: const ValueKey('downloads-library-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Baixados', horizontalPadding: 0),
        _DownloadsCoverflow(
          downloads: ref.watch(downloadsProvider),
          horizontalPadding: 0,
          onOpenEpisodes: (card) => showAppBottomSheet(
            context,
            (_) => _DownloadedEpisodesSheet(card: card),
          ),
        ),
      ],
    );
  }
}

/// "Continuar assistindo" em cards largos: imagem horizontal, título,
/// episódio e tempo restante, barra de progresso e botão de play.
class _WideContinueShelf extends StatelessWidget {
  const _WideContinueShelf({
    required this.entries,
    required this.onOpenContent,
    required this.supportsPlayback,
    required this.horizontalPadding,
  });

  final AsyncValue<List<ProgressEntry>> entries;
  final ValueChanged<String> onOpenContent;
  final bool supportsPlayback;
  final double horizontalPadding;

  static double cardWidth(BuildContext context) =>
      (MediaQuery.sizeOf(context).width * 0.6).clamp(200.0, 280.0);

  /// Imagem 16:9; o texto fica abaixo dela, fora do card.
  static double imageHeight(double width) => width * 9 / 16;
  static const captionHeight = 40.0;

  @override
  Widget build(BuildContext context) {
    final width = cardWidth(context);
    final imageHeight = _WideContinueShelf.imageHeight(width);
    final height = imageHeight + captionHeight;
    return entries.when(
      loading: () => SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: SkeletonBox(
                width: width,
                height: imageHeight,
                borderRadius: 10,
              ),
            ),
          ],
        ),
      ),
      error: (error, _) => ProgressHistoryErrorView(
        error: error,
        buildCache: (cached) => _WideContinueShelf(
          entries: AsyncData(cached),
          onOpenContent: onOpenContent,
          supportsPlayback: supportsPlayback,
          horizontalPadding: horizontalPadding,
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Text(
              'Comece a assistir algo e retome de onde parou por aqui.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppChromeColors.foreground(
                  context,
                ).withValues(alpha: 0.6),
                fontSize: 16,
              ),
            ),
          );
        }
        final visible = items.take(8).toList(growable: false);
        return SizedBox(
          key: const ValueKey('library-continue-carousel'),
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            itemCount: visible.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final entry = visible[index];
              return _WideContinueCard(
                key: ValueKey('library-continue-card-${entry.contentId}'),
                entry: entry,
                width: width,
                imageHeight: imageHeight,
                loadArtwork: supportsPlayback,
                onOpenDetails: () => onOpenContent(entry.contentId),
                onTap: () {
                  if (!supportsPlayback) {
                    onOpenContent(entry.contentId);
                    return;
                  }
                  context.push(
                    Uri(
                      path: '${PlayerPage.routeName}/${entry.contentId}',
                      queryParameters: entry.episodeId == null
                          ? null
                          : {'episodeId': entry.episodeId!},
                    ).toString(),
                    extra: PlayerRouteArgs(contentTitle: entry.title),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}

class _WideContinueCard extends ConsumerWidget {
  const _WideContinueCard({
    super.key,
    required this.entry,
    required this.width,
    required this.imageHeight,
    required this.loadArtwork,
    required this.onTap,
    required this.onOpenDetails,
  });

  final ProgressEntry entry;
  final double width;
  final double imageHeight;
  final bool loadArtwork;
  final VoidCallback onTap;
  final VoidCallback onOpenDetails;

  /// A API de progresso só traz a capa vertical: a imagem horizontal (do
  /// episódio, ou a do programa) vem do detalhe, que fica em cache.
  String _artwork(WidgetRef ref) {
    if (!loadArtwork) return entry.thumbnailUrl;
    final detail = ref.watch(contentDetailProvider(entry.contentId)).value;
    if (detail == null) return entry.thumbnailUrl;
    final episodeId = entry.episodeId;
    if (episodeId != null) {
      for (final season in detail.seasons) {
        for (final episode in season.episodes) {
          if (episode.id == episodeId && episode.thumbnailUrl.isNotEmpty) {
            return episode.thumbnailUrl;
          }
        }
      }
    }
    return detail.heroImageUrl.isNotEmpty
        ? detail.heroImageUrl
        : entry.thumbnailUrl;
  }

  String get _subtitle {
    final parts = <String>[
      if (entry.displaySubtitle.isNotEmpty) entry.displaySubtitle,
    ];
    final duration = entry.durationSeconds;
    if (!entry.isNextEpisode &&
        duration != null &&
        duration > 0 &&
        entry.positionSeconds > 0) {
      final minutes = ((duration - entry.positionSeconds) / 60).ceil();
      if (minutes > 0) parts.add('$minutes min restantes');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subtitle = _subtitle;
    final caption = TextStyle(
      color: Colors.white.withValues(alpha: 0.6),
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
    );
    // Como na referência: a imagem fica limpa (só a barra de progresso na
    // borda de baixo) e episódio/tempo restante vêm abaixo dela.
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: entry.title,
            child: Material(
              color: const Color(0xFF15181B),
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: width,
                  height: imageHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CatalogArtwork(
                        url: _artwork(ref),
                        width: width,
                        height: imageHeight,
                        title: entry.title,
                      ),
                      if (entry.showProgress)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _BladeProgress(value: entry.progressPercent),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: _WideContinueShelf.captionHeight,
            child: Row(
              children: [
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    subtitle.isEmpty ? entry.title : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: caption,
                  ),
                ),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    key: ValueKey('library-continue-menu-${entry.contentId}'),
                    tooltip: 'Opções de ${entry.title}',
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    color: Colors.white.withValues(alpha: 0.75),
                    onPressed: () => _showOptions(context),
                    icon: const Icon(Icons.more_vert_rounded),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showOptions(BuildContext context) {
    showAppBottomSheet<void>(
      context,
      (sheetContext) => AppBottomSheetShell(
        header: Text(
          entry.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Continuar assistindo',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onTap();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Ver detalhes',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onOpenDetails();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra de progresso em "lâmina": fio fino, que clareia até a ponta e
/// termina num brilho curto, sobre um trilho quase transparente.
class _BladeProgress extends StatelessWidget {
  const _BladeProgress({required this.value});

  final double value;

  static const _height = 2.5;

  @override
  Widget build(BuildContext context) {
    final progress = value.clamp(0.0, 1.0);
    return SizedBox(
      key: const ValueKey('library-continue-blade'),
      height: _height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final filled = constraints.maxWidth * progress;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ColoredBox(color: Colors.white.withValues(alpha: 0.16)),
              ),
              if (filled > 0)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: filled,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.55),
                          Colors.white,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.35),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              if (filled > 0)
                // Ponta da lâmina: brilho curto no fim do trecho assistido.
                Positioned(
                  left: filled - 10,
                  top: 0,
                  bottom: 0,
                  width: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.9),
                          blurRadius: 6,
                          spreadRadius: 0.5,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
