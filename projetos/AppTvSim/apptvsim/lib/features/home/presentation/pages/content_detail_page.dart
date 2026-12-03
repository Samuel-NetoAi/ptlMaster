import '../../../../app/services/auth_storage.dart';
import '../../../../app/services/session_service.dart';
import '../../../canais/data/canal_store.dart';
import '../../data/content_share_repository.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../../player/data/player_repository.dart';
import '../../data/models/playback_episode_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/content_detail.dart';
import '../../data/models/content_card.dart';
import '../../data/models/content_recommendations.dart';
import '../../data/models/temporary_synopsis.dart';
import '../../../player/presentation/pages/player_page.dart';
import '../providers/catalog_providers.dart';
import '../widgets/content_download_controls.dart';
import '../widgets/catalog_widgets.dart';
import '../widgets/content_details_panel.dart';
import '../widgets/movie_details_panel.dart';
import '../widgets/program_title_artwork.dart';
import 'main_shell_page.dart';
import '../../../../app/widgets/content_rating_badge.dart';

class ContentDetailPage extends ConsumerWidget {
  const ContentDetailPage({required this.contentId, super.key});

  static const routeName = '/content';

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(contentDetailProvider(contentId));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) context.go(MainShellPage.routeName);
      },
      child: Scaffold(
        body: detail.when(
          loading: () => const _DetailLoadingState(),
          error: (_, _) => const _DetailErrorState(),
          data: (content) => _ContentDetailView(content: content),
        ),
      ),
    );
  }
}

class _ContentDetailView extends ConsumerStatefulWidget {
  const _ContentDetailView({required this.content});

  final ContentDetail content;

  @override
  ConsumerState<_ContentDetailView> createState() => _ContentDetailViewState();
}

class _ContentDetailViewState extends ConsumerState<_ContentDetailView> {
  late ContentSeason? _selectedSeason = widget.content.seasons.isEmpty
      ? null
      : widget.content.seasons.first;
  final _scrollController = ScrollController();
  final _recommendationAnchor = GlobalKey();
  double? _gestureStartOffset;
  bool _snapping = false;
  bool _sharing = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0 || _snapping) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _gestureStartOffset = notification.metrics.pixels;
    }
    if (notification is ScrollEndNotification && _gestureStartOffset != null) {
      final start = _gestureStartOffset!;
      _gestureStartOffset = null;
      final anchor = _recommendationAnchor.currentContext?.findRenderObject();
      if (anchor == null || !_scrollController.hasClients) return false;
      final viewport = RenderAbstractViewport.of(anchor);
      final target = viewport
          .getOffsetToReveal(anchor, 0)
          .offset
          .clamp(0.0, _scrollController.position.maxScrollExtent);
      final offset = _scrollController.offset;
      // Only finish a deliberate downward traversal of the introductory area.
      // Scrolling through episodes or back toward the artwork remains free.
      if (offset - start > 24 &&
          start < target &&
          (offset - target).abs() > 1) {
        _snapping = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollController.hasClients) {
            _snapping = false;
            return;
          }
          _scrollController
              .animateTo(
                target,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() => _snapping = false);
        });
      }
    }
    return false;
  }

  bool _openingPlayback = false;
  bool _showDetails = false;
  bool _showMovieRelated = false;
  bool _liked = false;
  bool _disliked = false;

  @override
  void didUpdateWidget(covariant _ContentDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content.id != widget.content.id) {
      _showDetails = false;
      _showMovieRelated = false;
    }
    final previousSeasonId = _selectedSeason?.id;
    _selectedSeason =
        widget.content.seasons
            .where((season) => season.id == previousSeasonId)
            .firstOrNull ??
        widget.content.seasons.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final content = widget.content;
    final selectedSeason = _selectedSeason;
    final heroHeight = (MediaQuery.sizeOf(context).width * 1.30).clamp(
      440.0,
      560.0,
    );
    final watchlist = ref.watch(watchlistControllerProvider);
    final isSaved =
        watchlist.value?.any((entry) => entry.contentId == content.id) ??
        content.inWatchlist;
    final supportsRecommendations =
        content.isSeriesLike || content.type == 'movie';
    final releaseFeed = supportsRecommendations
        ? ref.watch(catalogNewReleasesProvider)
        : const AsyncData<List<ContentCard>>([]);
    final featuredFeed = supportsRecommendations
        ? ref.watch(catalogTrendingProvider)
        : const AsyncData<List<ContentCard>>([]);
    final sampleMode = ref.watch(recommendationSampleModeProvider);
    final recommendations = supportsRecommendations
        ? ref
              .watch(
                content.isSeriesLike
                    ? catalogSeriesProvider
                    : catalogMoviesProvider,
              )
              .whenData(
                (catalog) => ContentRecommendationRows(
                  content,
                  catalog,
                  releases: releaseFeed.value ?? const [],
                  featured: featuredFeed.value ?? const [],
                  allowSampleRepetition: sampleMode,
                ),
              )
        : null;
    final hasRecommendations =
        recommendations != null &&
        (recommendations.isLoading ||
            recommendations.value?.isNotEmpty == true);
    final hasEpisodes = content.isSeriesLike && selectedSeason != null;
    final isMovie = content.type == 'movie';
    final detailsSelected = isMovie
        ? !_showMovieRelated
        : !content.isSeriesLike || _showDetails;
    final showRecommendations =
        hasRecommendations && (!isMovie || _showMovieRelated);

    Future<void> openPlayer({ContentEpisode? episode}) async {
      if (_openingPlayback) return;
      final scope = ref.read(libraryScopeProvider);
      setState(() => _openingPlayback = true);
      try {
        var targetEpisode = episode;
        if (targetEpisode == null && content.isSeriesLike) {
          if (await AuthStorage.instance.hasToken()) {
            final progress = await PlayerRepository.instance.getProgress(
              content.id,
            );
            targetEpisode = selectPlaybackEpisode(
              content,
              progressEpisodeId: progress.episodeId,
              completed: progress.completed,
            );
          } else {
            targetEpisode = selectPlaybackEpisode(content);
          }
          if (targetEpisode == null) {
            throw StateError('Sem episódios disponíveis.');
          }
        }
        if (!context.mounted || ref.read(libraryScopeProvider) != scope) return;
        final location = Uri(
          path: '${PlayerPage.routeName}/${content.id}',
          queryParameters: targetEpisode == null
              ? null
              : {'episodeId': targetEpisode.id},
        );
        context.push(
          location.toString(),
          extra: PlayerRouteArgs(
            contentTitle: content.title,
            episodeTitle: targetEpisode == null
                ? null
                : '${targetEpisode.label} • ${targetEpisode.title}',
          ),
        );
      } catch (_) {
        if (context.mounted && ref.read(libraryScopeProvider) == scope) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Não foi possível abrir o conteúdo. Tente novamente.',
              ),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _openingPlayback = false);
      }
    }

    Future<void> shareContent() async {
      if (_sharing) return;
      final canal = CanalStore.instance.current;
      final revision = SessionService.instance.revision;
      if (canal == null) return;
      setState(() => _sharing = true);
      try {
        final uri = await ContentShareRepository.instance.getLink(
          content.id,
          canalSlug: canal.slug,
        );
        if (!context.mounted ||
            !SessionService.instance.isCurrent(revision) ||
            CanalStore.instance.current?.id != canal.id) {
          return;
        }
        final text = '${content.title}\n$uri';
        final box = context.findRenderObject() as RenderBox?;
        try {
          await SharePlus.instance.share(
            ShareParams(
              text: text,
              sharePositionOrigin: box == null
                  ? null
                  : box.localToGlobal(Offset.zero) & box.size,
            ),
          );
        } catch (_) {
          await Clipboard.setData(ClipboardData(text: text));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Link do conteúdo copiado.')),
            );
          }
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Não foi possível compartilhar agora. Tente novamente mais tarde.',
                ),
              ),
            );
        }
      } finally {
        if (mounted) setState(() => _sharing = false);
      }
    }

    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: _handleScroll,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverAppBar(
              pinned: true,
              stretch: true,
              expandedHeight: heroHeight,
              backgroundColor: theme.scaffoldBackgroundColor,
              surfaceTintColor: Colors.transparent,
              leading: IconButton(
                onPressed: () => context.go(MainShellPage.routeName),
                tooltip: 'Voltar',
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                color: Colors.white,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.32),
                  shape: const CircleBorder(),
                ),
              ),
              actions: [
                IconButton(
                  onPressed: _sharing ? null : shareContent,
                  tooltip: 'Compartilhar',
                  icon: const Icon(Icons.ios_share_outlined, size: 20),
                  color: Colors.white,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.32),
                    shape: const CircleBorder(),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              flexibleSpace: FlexibleSpaceBar(
                stretchModes: const [StretchMode.zoomBackground],
                background: Stack(
                  key: const ValueKey('content-detail-hero'),
                  fit: StackFit.expand,
                  children: [
                    CatalogArtwork(
                      url: content.heroImageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      title: content.title,
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              theme.scaffoldBackgroundColor,
                              theme.scaffoldBackgroundColor,
                              theme.scaffoldBackgroundColor.withValues(
                                alpha: 0.92,
                              ),
                              Colors.black.withValues(alpha: 0.36),
                              Colors.transparent,
                            ],
                            stops: const [0, 0.14, 0.3, 0.56, 0.84],
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.48),
                              Colors.transparent,
                            ],
                            stops: const [0, 0.26],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 18,
                      child: _CollapsingHeroDetails(
                        heroHeight: heroHeight,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (content.isPremium)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.32),
                                  ),
                                ),
                                child: Text(
                                  'EXCLUSIVO',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                            if (content.isPremium) const SizedBox(height: 10),
                            ProgramTitleArtwork(
                              title: content.title,
                              imageUrl: content.titleArtworkUrl,
                            ),
                            const SizedBox(height: 9),
                            _HeroMetadataLine(content: content),
                            const SizedBox(height: 15),
                            ElevatedButton.icon(
                              key: const ValueKey(
                                'content-detail-primary-action',
                              ),
                              onPressed: _openingPlayback
                                  ? null
                                  : () => openPlayer(),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 20,
                              ),
                              label: Text(content.ctaLabel),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                minimumSize: const Size.fromHeight(44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  ContentDownloadButton(
                    content: content,
                    season: content.isSeriesLike ? selectedSeason : null,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _ActionIconButton(
                        icon: isSaved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_add_outlined,
                        label: isSaved ? 'Na lista' : 'Minha lista',
                        active: isSaved,
                        onTap: () async {
                          try {
                            await ref
                                .read(watchlistControllerProvider.notifier)
                                .toggle(content.id);
                          } catch (_) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Não foi possível atualizar seus favoritos. Tente novamente.',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                      _ActionIconButton(
                        icon: _liked
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        label: 'Curtir',
                        active: _liked,
                        onTap: () => setState(() {
                          _liked = !_liked;
                          if (_liked) _disliked = false;
                        }),
                      ),
                      _ActionIconButton(
                        icon: _disliked
                            ? Icons.thumb_down_rounded
                            : Icons.thumb_down_outlined,
                        label: 'Não tenho interesse',
                        active: _disliked,
                        onTap: () => setState(() {
                          _disliked = !_disliked;
                          if (_disliked) _liked = false;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ExpandableSynopsis(
                    text: TemporarySynopsis.resolve(
                      content.synopsis,
                      contentId: content.id,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ]),
              ),
            ),
            SliverLayoutBuilder(
              builder: (context, constraints) => SliverToBoxAdapter(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: showRecommendations
                        ? 0
                        : (constraints.viewportMainAxisExtent -
                                  MediaQuery.paddingOf(context).top -
                                  kToolbarHeight)
                              .clamp(0.0, double.infinity),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Column(
                      key: ValueKey(
                        detailsSelected
                            ? 'content-detail-details-section'
                            : isMovie
                            ? 'content-detail-related-section'
                            : 'content-detail-episodes-section',
                      ),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KeyedSubtree(
                          key: _recommendationAnchor,
                          child: ContentDetailTabs(
                            hasEpisodesTab: content.isSeriesLike,
                            hasRelatedTab: isMovie,
                            detailsSelected: detailsSelected,
                            onSelectDetails: (selected) => setState(() {
                              if (isMovie) {
                                _showMovieRelated = !selected;
                              } else {
                                _showDetails = selected;
                              }
                            }),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (detailsSelected && isMovie)
                          MovieDetailsPanel(
                            content: content,
                            synopsis: _ExpandableSynopsis(
                              text: TemporarySynopsis.resolve(
                                content.synopsis,
                                contentId: content.id,
                              ),
                              textKey: const ValueKey('movie-detail-synopsis'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                                fontSize: 14,
                                height: 1.45,
                              ),
                            ),
                          )
                        else if (detailsSelected)
                          ContentDetailsPanel(content: content)
                        else if (isMovie) ...[
                          if (!hasRecommendations)
                            const Text(
                              'Nenhum conteúdo relacionado disponível.',
                            ),
                        ] else if (hasEpisodes) ...[
                          _SeasonSelector(
                            key: const ValueKey(
                              'content-detail-season-selector',
                            ),
                            selectedSeason: selectedSeason,
                            seasons: content.seasons,
                            onSelect: (season) =>
                                setState(() => _selectedSeason = season),
                          ),
                          const SizedBox(height: 16),
                          ...selectedSeason.episodes.map(
                            (episode) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _EpisodeCard(
                                episode: episode,
                                onTap: () => openPlayer(episode: episode),
                                downloadAction: EpisodeDownloadButton(
                                  content: content,
                                  season: selectedSeason,
                                  episode: episode,
                                ),
                              ),
                            ),
                          ),
                        ] else
                          const Text('Episódios ainda não disponíveis.'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (showRecommendations)
              SliverLayoutBuilder(
                builder: (context, constraints) => SliverToBoxAdapter(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                          (constraints.viewportMainAxisExtent -
                                  MediaQuery.paddingOf(context).top -
                                  kToolbarHeight)
                              .clamp(0.0, double.infinity),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(
                        content.isSeriesLike
                            ? 'content-detail-series-recommendations'
                            : 'content-detail-movie-recommendations',
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var index = 0; index < 5; index++)
                            CarouselSection(
                              title:
                                  recommendations.value?.shelves[index].title ??
                                  [
                                    content.isSeriesLike
                                        ? 'Séries semelhantes'
                                        : 'Mais como este',
                                    'Sugestões para você',
                                    'Novidades para você',
                                    'Em destaque',
                                    'Continue explorando',
                                  ][index],
                              data: recommendations.whenData(
                                (rows) => rows.shelves[index].items,
                              ),
                              onCardTap: (item) => context.pushReplacement(
                                '${ContentDetailPage.routeName}/${item.id}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (recommendations == null &&
                (!content.isSeriesLike || selectedSeason == null))
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

class _CollapsingHeroDetails extends StatelessWidget {
  const _CollapsingHeroDetails({required this.heroHeight, required this.child});

  final double heroHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final minExtent = settings?.minExtent ?? kToolbarHeight;
    final maxExtent = settings?.maxExtent ?? heroHeight;
    final currentExtent = settings?.currentExtent ?? maxExtent;
    final collapseProgress = maxExtent == minExtent
        ? 1.0
        : ((currentExtent - minExtent) / (maxExtent - minExtent)).clamp(
            0.0,
            1.0,
          );
    final opacity = ((collapseProgress - 0.62) / 0.24).clamp(0.0, 1.0);

    return IgnorePointer(
      ignoring: opacity < 0.25,
      child: Opacity(
        key: const ValueKey('content-detail-hero-details'),
        opacity: opacity,
        child: child,
      ),
    );
  }
}

class _ExpandableSynopsis extends StatefulWidget {
  const _ExpandableSynopsis({
    required this.text,
    required this.style,
    this.textKey = const ValueKey('content-detail-synopsis'),
  });
  final String text;
  final TextStyle? style;
  final Key textKey;

  @override
  State<_ExpandableSynopsis> createState() => _ExpandableSynopsisState();
}

class _ExpandableSynopsisState extends State<_ExpandableSynopsis> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant _ExpandableSynopsis oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;
        painter.dispose();
        return Semantics(
          button: canExpand,
          expanded: canExpand ? _expanded : null,
          hint: canExpand
              ? (_expanded ? 'Recolher sinopse' : 'Expandir sinopse')
              : null,
          child: InkWell(
            onTap: canExpand
                ? () => setState(() => _expanded = !_expanded)
                : null,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  widget.text,
                  key: widget.textKey,
                  maxLines: _expanded ? null : 3,
                  overflow: _expanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: widget.style,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = active ? cs.primary : cs.onSurface;
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.padded,
        backgroundColor: active
            ? cs.primary.withValues(alpha: 0.12)
            : cs.surfaceContainerLow,
        side: BorderSide(color: active ? cs.primary : cs.outlineVariant),
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

class _HeroMetadataLine extends StatelessWidget {
  const _HeroMetadataLine({required this.content});

  final ContentDetail content;

  @override
  Widget build(BuildContext context) {
    final labels = <String?>[
      '${content.releaseYear}',
      content.formattedDuration,
    ].nonNulls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (ContentRatingBadge.previewRating(content.rating, content.id) !=
                null) ...[
              InkWell(
                onTap: () => showRatingPreview(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ContentRatingBadge(
                    rating: ContentRatingBadge.previewRating(
                      content.rating,
                      content.id,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                labels.join('  •  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (content.genres.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            content.formattedGenres,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

class _SeasonSelector extends StatelessWidget {
  const _SeasonSelector({
    super.key,
    required this.selectedSeason,
    required this.seasons,
    required this.onSelect,
  });

  final ContentSeason selectedSeason;
  final List<ContentSeason> seasons;
  final ValueChanged<ContentSeason> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      child: Row(
        children: [
          for (var index = 0; index < seasons.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            ChoiceChip(
              label: Text(
                '${seasons[index].title} (${seasons[index].episodes.length} episódios)',
              ),
              selected: seasons[index].id == selectedSeason.id,
              onSelected: (_) => onSelect(seasons[index]),
              showCheckmark: false,
              side: BorderSide(
                color: seasons[index].id == selectedSeason.id
                    ? cs.onSurface
                    : cs.outlineVariant,
              ),
              backgroundColor: cs.surface,
              selectedColor: cs.onSurface,
              labelStyle: theme.textTheme.labelLarge?.copyWith(
                color: seasons[index].id == selectedSeason.id
                    ? cs.surface
                    : cs.onSurface,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.35,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.onTap,
    required this.downloadAction,
  });

  final ContentEpisode episode;
  final VoidCallback onTap;
  final Widget downloadAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Row(
                    children: [
                      Flexible(
                        flex: 3,
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CatalogArtwork(
                                  url: episode.thumbnailUrl,
                                  width: double.infinity,
                                  height: double.infinity,
                                  title: episode.title,
                                ),
                                const Positioned(
                                  left: 6,
                                  bottom: 6,
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${episode.number}. ${episode.title}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${episode.durationMinutes} min',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              downloadAction,
            ],
          ),
          if (TemporarySynopsis.resolve(
            episode.synopsis,
            episode: true,
          ).trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              TemporarySynopsis.resolve(episode.synopsis, episode: true),
              key: ValueKey('episode-synopsis-${episode.id}'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailLoadingState extends StatelessWidget {
  const _DetailLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

class _DetailErrorState extends StatelessWidget {
  const _DetailErrorState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Não foi possível carregar este conteúdo.',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              'Tente voltar para a home e abrir novamente.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
