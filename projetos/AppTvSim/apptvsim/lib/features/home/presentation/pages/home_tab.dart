import '../../data/models/home_discovery_policy.dart';
import '../../data/models/home_catalog_classification.dart';
import '../widgets/progress_history_error_view.dart';
import '../../../player/data/player_repository.dart';
import '../../../player/presentation/pages/player_page.dart';
import '../../data/models/playback_episode_selection.dart';
import '../providers/catalog_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/channel_category_tabs.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';

import '../../data/models/content_card.dart';
import '../../data/models/content_tag.dart';
import '../../data/models/progress_entry.dart';
import '../sources/home_data_source.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/catalog_widgets.dart';
import '../widgets/motion_bottom_bar.dart';
import 'category_content_page.dart';
import 'content_detail_page.dart';

// ─── Home Tab ─────────────────────────────────────────────────────────────

/// Home canônica de qualquer canal. Estrutura e componentes permanecem
/// estáveis; [dataSource] fornece apenas conteúdo e capacidades do tenant.
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({
    super.key,
    required this.onLibraryTap,
    required this.onDtvTap,
    this.onSearchTap,
    this.showTopBar = true,
    this.useThemeSurfaces,
    this.dataSource = tvSimHomeDataSource,
  });

  /// Troca para a aba Perfil, onde "Minha Biblioteca" fica disponível sem
  /// empilhar uma rota nova.
  final VoidCallback onLibraryTap;

  /// Abre a porta de entrada do DTV (rota própria, empilhada).
  final VoidCallback onDtvTap;
  final VoidCallback? onSearchTap;
  final bool showTopBar;
  final bool? useThemeSurfaces;
  final HomeDataSource dataSource;

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  String? _selectedCategorySlug;
  final _scrollController = ScrollController();
  bool _headerVisible = true;
  bool _openingPlayback = false;
  bool _headerHasBackground = false;
  double _directionStart = 0;
  double _previousOffset = 0;
  bool? _scrollingDown;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateHeader);
  }

  void _updateHeader() {
    final position = _scrollController.position;
    final offset = position.pixels.clamp(0.0, position.maxScrollExtent);
    final delta = offset - _previousOffset;
    _previousOffset = offset;
    if (offset <= 0) {
      _directionStart = 0;
      _scrollingDown = null;
      if (!_headerVisible || _headerHasBackground) {
        setState(() {
          _headerVisible = true;
          _headerHasBackground = false;
        });
      }
      return;
    }
    if (delta == 0) return;
    final scrollingDown = delta > 0;
    if (_scrollingDown != scrollingDown) {
      _directionStart = offset - delta;
      _scrollingDown = scrollingDown;
    }
    // Evita alternar o header com pequenas oscilações do gesto.
    if ((offset - _directionStart).abs() < 8) return;
    final visible = !scrollingDown;
    if (_headerVisible != visible || !_headerHasBackground) {
      setState(() {
        _headerVisible = visible;
        _headerHasBackground = true;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataSource.id != widget.dataSource.id) {
      _selectedCategorySlug = null;
    }
  }

  void _openContentDetail(BuildContext context, String contentId) {
    if (!widget.dataSource.supportsContentNavigation) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Os detalhes estarão disponíveis quando este catálogo for publicado.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    context.push('${ContentDetailPage.routeName}/$contentId');
  }

  Future<void> _playContent(String contentId) async {
    if (_openingPlayback) return;
    _openingPlayback = true;
    try {
      final content = await ref.refresh(
        contentDetailProvider(contentId).future,
      );
      final progress = await PlayerRepository.instance.getProgress(contentId);
      if (!mounted) return;
      final episode = selectPlaybackEpisode(
        content,
        progressEpisodeId: progress.episodeId,
        completed: progress.completed,
      );
      if (content.isSeriesLike && episode == null) {
        throw StateError('No published episodes');
      }
      final location = Uri(
        path: '${PlayerPage.routeName}/$contentId',
        queryParameters: episode == null ? null : {'episodeId': episode.id},
      );
      context.push(
        location.toString(),
        extra: PlayerRouteArgs(
          contentTitle: content.title,
          episodeTitle: episode == null
              ? null
              : '${episode.label} • ${episode.title}',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível iniciar o conteúdo. Tente novamente.',
          ),
        ),
      );
    } finally {
      _openingPlayback = false;
    }
  }

  /// Destino da seta "ver mais" de qualquer prateleira de categoria — abre os
  /// itens já carregados dela em grade, sem precisar de endpoint novo.
  void _openCategory(String title, List<ContentCard> items) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryContentPage(
          title: title,
          items: items,
          onCardTap: (card) => _openContentDetail(context, card.id),
        ),
      ),
    );
  }

  Future<void> _onRefresh() async {
    try {
      await widget.dataSource.refresh(ref);
    } catch (_) {
      // Os providers preservam a falha e exibem a ação de recuperação.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = widget.dataSource.watch(ref);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // O Scaffold principal usa extendBody, então o inset inferior recebido
    // aqui inclui a bottom bar flutuante. Encerra a área rolável no topo da
    // pílula para que a última linha de pôsteres não fique escondida atrás
    // dela.
    final bottomNavClearance = bottomInset > MotionBottomBar.pillTopInset
        ? bottomInset - MotionBottomBar.pillTopInset
        : 0.0;
    final activeTag = _resolveSelectedTag(
      sections.categories,
      _selectedCategorySlug,
    );
    final typeFilter = activeTag?.typeFilter;
    final hero = _filterHeroByType(sections.hero, typeFilter);
    final exclusives = _filterCardsByType(sections.exclusives, typeFilter);
    final topTen = _filterCardsByType(sections.topTen, typeFilter);
    final useThemeSurfaces =
        widget.useThemeSurfaces ?? widget.dataSource.useThemeSurfaces;
    final background = useThemeSurfaces
        ? theme.scaffoldBackgroundColor
        : AppChromeColors.background(context);

    final hasCategories =
        sections.categories.isLoading ||
        (sections.categories.value?.isNotEmpty ?? false);
    final headerHeight =
        MediaQuery.paddingOf(context).top +
        2 +
        ChannelLayoutTokens.headerLogoRowHeight +
        (hasCategories
            ? 2 +
                  ChannelLayoutTokens.categoryBarHeight +
                  ChannelLayoutTokens.categoryBottomPadding
            : 0);

    // Reserve the black header area so the featured programs start below it.
    return SafeArea(
      top: false,
      bottom: false,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            key: const ValueKey('canonical-home-surface'),
            color: background,
          ),
          if (useThemeSurfaces)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.9, -0.55),
                      radius: 1.15,
                      colors: [
                        theme.colorScheme.primary.withValues(alpha: 0.1),
                        background.withValues(alpha: 0.2),
                        Colors.transparent,
                      ],
                      stops: const [0, 0.34, 1],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      background.withValues(alpha: 0.1),
                      Colors.transparent,
                      background.withValues(alpha: 0.12),
                    ],
                    stops: const [0, 0.58, 1],
                  ),
                ),
              ),
            ),
          ),
          // Header remains above the scroll and slides away when scrolling down.
          RefreshIndicator(
            onRefresh: _onRefresh,
            color: Theme.of(context).colorScheme.primary,
            backgroundColor: Theme.of(context).colorScheme.surface,
            child: CustomScrollView(
              key: const ValueKey('canonical-home-scroll'),
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.showTopBar)
                        SizedBox(
                          key: const ValueKey('home-header-clearance'),
                          height: headerHeight,
                        ),
                      if (!widget.showTopBar)
                        _CategoryTabs(
                          tags: sections.categories,
                          selectedSlug: activeTag?.slug,
                          onSelected: (tag) =>
                              setState(() => _selectedCategorySlug = tag.slug),
                        ),
                      _HeroBanner(
                        items: hero,
                        onPlayContent: _playContent,
                        onOpenContent: (contentId) =>
                            _openContentDetail(context, contentId),
                      ),
                      const SizedBox(height: 20),
                      // O conteúdo filtrado por categoria desliza pro
                      // lado a cada troca de aba (ver
                      // ChannelCategoryTabs, que já desliza o
                      // indicador) — dá evidência de que a seleção
                      // mudou, em vez de só trocar os cards sem aviso.
                      // Só embrulha as seções que realmente mudam com
                      // o filtro — Continuar assistindo/Minha lista
                      // ficam fora, mesma posição de sempre.
                      if (!sections.usesDiscoveryLayout)
                        _SlidingFilteredContent(
                          filterKey: typeFilter ?? 'all',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Reaproveita os dados de "Novidades da
                              // Semana" (sem campo/tag de exclusividade
                              // no backend ainda) — a mesma lista
                              // reaparece mais abaixo, em
                              // _FilteredCatalogSections, com o nome
                              // real.
                              CarouselSection(
                                title: sections.exclusivesTitle,
                                data: exclusives,
                                preserveWhenUnavailable: true,
                                onSeeAll: () => _openCategory(
                                  sections.exclusivesTitle,
                                  exclusives.value ?? const [],
                                ),
                                onCardTap: (card) =>
                                    _openContentDetail(context, card.id),
                              ),
                              CarouselSection(
                                title: sections.topTenTitle,
                                data: topTen,
                                variant: CarouselSectionVariant.topTen,
                                preserveWhenUnavailable: true,
                                onSeeAll: () => _openCategory(
                                  sections.topTenTitle,
                                  topTen.value ?? const [],
                                ),
                                onCardTap: (card) =>
                                    _openContentDetail(context, card.id),
                              ),
                            ],
                          ),
                        ),
                      _ContinueWatchingShelf(
                        entries: sections.continueWatching,
                        maxItems: sections.usesDiscoveryLayout
                            ? HomeDiscoveryPolicy.continueLimit
                            : null,
                        hideWhenEmpty: sections.usesDiscoveryLayout,
                        supportsPlayback:
                            widget.dataSource.supportsContentNavigation,
                        onSeeAll: widget.onLibraryTap,
                        onOpenContent: (contentId) =>
                            _openContentDetail(context, contentId),
                      ),
                      if (!sections.usesDiscoveryLayout)
                        sections.watchlist.when(
                          loading: () => const SizedBox.shrink(),
                          error: (_, _) => const SizedBox.shrink(),
                          data: (items) {
                            if (items.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return CarouselSection(
                              title: 'Minha lista',
                              data: AsyncValue.data(items),
                              // Troca de aba (Issue 102) — empilhar a rota
                              // do WatchlistPage aqui derrubava a bottom bar.
                              onSeeAll: widget.onLibraryTap,
                              onCardTap: (card) =>
                                  _openContentDetail(context, card.id),
                            );
                          },
                        ),
                      _SlidingFilteredContent(
                        filterKey: typeFilter ?? 'all',
                        child: _HomeCatalogShelves(
                          selectedType: typeFilter,
                          shelves:
                              sections.usesDiscoveryLayout && typeFilter != null
                              ? sections.browseShelves
                              : sections.shelves,
                          discoveryLayout: sections.usesDiscoveryLayout,
                          onSeeAll: _openCategory,
                          onCardTap: (card) =>
                              _openContentDetail(context, card.id),
                        ),
                      ),
                      SizedBox(height: 10 + bottomNavClearance),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.showTopBar)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_headerVisible,
                child: ExcludeSemantics(
                  excluding: !_headerVisible,
                  child: AnimatedSlide(
                    key: const ValueKey('home-header-slide'),
                    offset: _headerVisible ? Offset.zero : const Offset(0, -1),
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: ColoredBox(
                      key: const ValueKey('home-header-background'),
                      color: Colors.black,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppTopBar(
                            onDtvTap: widget.onDtvTap,
                            onSearchTap: widget.onSearchTap,
                            transparentBackground: true,
                            bottomPadding: 0,
                            topPadding: 2,
                          ),
                          _CategoryTabs(
                            tags: sections.categories,
                            selectedSlug: activeTag?.slug,
                            transparentBackground: true,
                            topPadding: 2,
                            onSelected: (tag) => setState(
                              () => _selectedCategorySlug = tag.slug,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  ContentTag? _resolveSelectedTag(
    AsyncValue<List<ContentTag>> tags,
    String? selectedSlug,
  ) {
    final values = tags.value;
    if (values == null || values.isEmpty) return null;
    if (selectedSlug != null) {
      for (final tag in values) {
        if (tag.slug == selectedSlug) return tag;
      }
    }
    return values.first;
  }
}

/// Filtra por [ContentCard.type] — usado para que os carrosséis do topo
/// (Exclusivos/Top 10, que misturam todos os tipos) reajam de fato à aba
/// selecionada em vez de só a grade filtrada lá embaixo.
AsyncValue<List<ContentCard>> _filterCardsByType(
  AsyncValue<List<ContentCard>> data,
  String? typeFilter,
) {
  if (typeFilter == null) return data;
  return data.whenData(
    (items) => items
        .where(
          (card) =>
              HomeCatalogClassification.matchesType(card.type, typeFilter),
        )
        .toList(),
  );
}

AsyncValue<List<HomeHeroEntry>> _filterHeroByType(
  AsyncValue<List<HomeHeroEntry>> data,
  String? typeFilter,
) {
  if (typeFilter == null) return data;
  return data.whenData(
    (items) => items
        .where(
          (entry) =>
              entry.contentType != null &&
              HomeCatalogClassification.matchesType(
                entry.contentType!,
                typeFilter,
              ),
        )
        .toList(growable: false),
  );
}

/// Anima a troca de [child] com um slide+fade sutil sempre que [filterKey]
/// muda — dá evidência visual de que a categoria selecionada mudou (ver
/// `ChannelCategoryTabs`, cujo indicador já desliza do mesmo jeito).
class _SlidingFilteredContent extends StatelessWidget {
  const _SlidingFilteredContent({required this.filterKey, required this.child});

  final String filterKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (transitionChild, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.05, 0),
            end: Offset.zero,
          ).animate(animation),
          child: transitionChild,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(filterKey), child: child),
    );
  }
}

// ─── Category Tabs ────────────────────────────────────────────────────────

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({
    required this.tags,
    required this.selectedSlug,
    required this.onSelected,
    this.transparentBackground = false,
    this.topPadding = ChannelLayoutTokens.categoryTopPadding,
  });

  final AsyncValue<List<ContentTag>> tags;
  final String? selectedSlug;
  final ValueChanged<ContentTag> onSelected;
  final bool transparentBackground;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return tags.when(
      loading: () => ChannelCategoryTabs.loading(
        transparentBackground: transparentBackground,
        topPadding: topPadding,
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (tags) {
        if (tags.isEmpty) return const SizedBox.shrink();
        final selectedIndex = tags.indexWhere(
          (tag) => tag.slug == selectedSlug,
        );
        return ChannelCategoryTabs(
          items: tags.map((tag) => tag.label).toList(growable: false),
          selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
          transparentBackground: transparentBackground,
          topPadding: topPadding,
          onSelected: (index) {
            final tag = tags[index];
            onSelected(tag);
          },
        );
      },
    );
  }
}

class _HomeCatalogShelves extends StatelessWidget {
  const _HomeCatalogShelves({
    required this.selectedType,
    required this.shelves,
    required this.onSeeAll,
    required this.onCardTap,
    this.discoveryLayout = false,
  });

  final bool discoveryLayout;
  final String? selectedType;
  final List<HomeShelfData> shelves;
  final void Function(String title, List<ContentCard> items) onSeeAll;
  final ValueChanged<ContentCard> onCardTap;

  @override
  Widget build(BuildContext context) {
    final candidates = shelves.where((shelf) {
      if (selectedType == null) return true;
      if (shelf.onlyWhenUnfiltered) return false;
      return shelf.contentType == null ||
          HomeCatalogClassification.matchesType(
            shelf.contentType!,
            selectedType,
          );
    }).toList();
    final filtered = [
      for (final shelf in candidates)
        _filterCardsByType(shelf.data, selectedType),
    ];
    final selected = HomeCatalogClassification.forHome(
      [
        for (var i = 0; i < candidates.length; i++)
          if (filtered[i].hasValue &&
              (!discoveryLayout ||
                  !candidates[i].isTheme ||
                  filtered[i].value!.length >=
                      HomeDiscoveryPolicy.themeMinimum))
            CatalogShelf(
              id: '$i',
              title: candidates[i].title,
              items: filtered[i].value ?? const [],
            ),
      ],
      previewLimit: discoveryLayout ? HomeDiscoveryPolicy.shelfLimit : null,
    ).map((shelf) => int.parse(shelf.id)).toSet();
    var themeCount = 0;
    final visible = <HomeShelfData>[];
    for (var i = 0; i < candidates.length; i++) {
      if (filtered[i].hasValue && !selected.contains(i)) continue;
      if (discoveryLayout &&
          candidates[i].isTheme &&
          ++themeCount > HomeDiscoveryPolicy.themeLimit) {
        continue;
      }
      visible.add(candidates[i]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final shelf in visible)
          GridSection(
            title: shelf.title,
            data: _filterCardsByType(shelf.data, selectedType),
            visibleItemCount: shelf.visibleItemCount,
            repeatToFill: shelf.repeatToFill,
            onSeeAll: () => onSeeAll(
              shelf.title,
              _filterCardsByType(shelf.data, selectedType).value ?? const [],
            ),
            onCardTap: onCardTap,
          ),
      ],
    );
  }
}

// ─── Hero Banner ──────────────────────────────────────────────────────────

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.items,
    required this.onOpenContent,
    required this.onPlayContent,
  });

  final AsyncValue<List<HomeHeroEntry>> items;
  final ValueChanged<String> onOpenContent;
  final ValueChanged<String> onPlayContent;

  @override
  Widget build(BuildContext context) {
    return items.when(
      loading: () => const ChannelHeroSkeleton(),
      error: (_, _) => const ChannelHeroUnavailable(),
      data: (entries) {
        if (entries.isEmpty) return const ChannelHeroUnavailable();

        final supportsNavigation = entries.every(
          (entry) => entry.supportsNavigation,
        );

        return ChannelHeroCarousel(
          items: entries.map((entry) => entry.item).toList(growable: false),
          imageBuilder: (context, item) {
            final entry = entries.firstWhere(
              (entry) => entry.item.id == item.id,
            );
            return Align(
              alignment: entry.imageAlignment,
              child: CatalogArtwork(
                url: entry.imageSource,
                width: double.infinity,
                height: double.infinity,
                title: entry.item.title,
                alignment: entry.imageAlignment,
              ),
            );
          },
          onItemTap: supportsNavigation
              ? (item) => onOpenContent(item.id)
              : null,
          // Cards locais sem destino no backend continuam oferecendo Play:
          // nesse caso o próprio hero reinicia a prévia de cinco segundos.
          enablePrimaryAction: true,
          onPrimaryAction: supportsNavigation
              ? (item) => onPlayContent(item.id)
              : null,
        );
      },
    );
  }
}

class _ContinueWatchingShelf extends StatelessWidget {
  const _ContinueWatchingShelf({
    required this.entries,
    this.maxItems,
    this.hideWhenEmpty = false,
    required this.onSeeAll,
    required this.onOpenContent,
    this.supportsPlayback = true,
  });

  final AsyncValue<List<ProgressEntry>> entries;
  final int? maxItems;
  final bool hideWhenEmpty;
  final VoidCallback onSeeAll;
  final ValueChanged<String> onOpenContent;
  final bool supportsPlayback;

  @override
  Widget build(BuildContext context) {
    return entries.when(
      loading: () => ChannelContentShelf(
        title: 'Continue assistindo',
        height: ChannelLayoutTokens.continueShelfHeight,
        itemCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        itemBuilder: (context, _) => SkeletonBox(
          width: ChannelLayoutTokens.continueCardWidth,
          height: ChannelLayoutTokens.continueShelfHeight,
          borderRadius: ChannelLayoutTokens.carouselCardRadius,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
      error: (error, _) => ProgressHistoryErrorView(
        error: error,
        buildCache: (cached) => _ContinueWatchingShelf(
          entries: AsyncData(cached),
          maxItems: maxItems,
          hideWhenEmpty: hideWhenEmpty,
          onOpenContent: onOpenContent,
          supportsPlayback: supportsPlayback,
          onSeeAll: onSeeAll,
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          if (hideWhenEmpty) return const SizedBox.shrink();
          return const ChannelContentShelfPlaceholder(
            title: 'Continue assistindo',
            height: ChannelLayoutTokens.continueShelfHeight,
            message: 'Você ainda não começou nenhum conteúdo',
          );
        }
        final visible = items.take(maxItems ?? items.length).toList();
        return ChannelContentShelf(
          title: 'Continue assistindo',
          height: ChannelLayoutTokens.continueShelfHeight,
          itemCount: visible.length,
          onSeeAll: onSeeAll,
          itemBuilder: (context, index) {
            final entry = visible[index];
            return ChannelContinueCard(
              title: entry.title,
              progress: entry.progressPercent,
              showProgress: entry.showProgress,
              subtitle: entry.displaySubtitle,
              onTap: () => !supportsPlayback
                  ? onOpenContent(entry.contentId)
                  : context.push(
                      Uri(
                        path: '${PlayerPage.routeName}/${entry.contentId}',
                        queryParameters: entry.episodeId == null
                            ? null
                            : {'episodeId': entry.episodeId!},
                      ).toString(),
                      extra: PlayerRouteArgs(contentTitle: entry.title),
                    ),
              image: CatalogArtwork(
                url: entry.thumbnailUrl,
                width: ChannelLayoutTokens.continueCardWidth,
                height: ChannelLayoutTokens.continueShelfHeight,
                title: entry.title,
              ),
            );
          },
        );
      },
    );
  }
}
