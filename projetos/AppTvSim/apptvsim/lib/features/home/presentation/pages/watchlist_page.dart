import '../widgets/progress_history_error_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:apptvsim/app/services/offline/offline_download.dart';
import 'package:apptvsim/app/services/offline/offline_download_settings.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';
import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/app_bottom_sheet.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';

import '../../../player/presentation/pages/player_page.dart';
import '../../../shorts/data/models/short_video.dart';
import '../../../shorts/presentation/pages/short_detail_page.dart';
import '../../../shorts/presentation/providers/short_providers.dart';
import '../../data/models/content_card.dart';
import '../../data/models/progress_entry.dart';
import '../../data/models/watchlist_entry.dart';
import '../providers/catalog_providers.dart';
import '../sources/library_data_source.dart';
import '../widgets/animated_progress_bar.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/catalog_widgets.dart';
import 'content_detail_page.dart';

part 'profile_library_sections.dart';

/// Biblioteca, seguindo o dashboard de referência: header padrão no topo
/// (acesso à conta via foto de perfil), programas favoritos, downloads e
/// conteúdos que o usuário ainda está assistindo.
class WatchlistPage extends ConsumerStatefulWidget {
  const WatchlistPage({
    super.key,
    this.title = 'Minha biblioteca',
    required this.onDtvTap,
    this.showTopBar = true,
    this.dataSource = tvSimLibraryDataSource,
  });

  final String title;

  /// Abre a porta de entrada do DTV (rota própria, empilhada).
  final VoidCallback onDtvTap;

  final bool showTopBar;
  final LibraryDataSource dataSource;

  @override
  ConsumerState<WatchlistPage> createState() => _WatchlistPageState();
}

class _WatchlistPageState extends ConsumerState<WatchlistPage> {
  void _openContent(String contentId) {
    if (!widget.dataSource.supportsContentNavigation) {
      _showUnavailable('Este conteúdo');
      return;
    }
    context.push('${ContentDetailPage.routeName}/$contentId');
  }

  void _openDownloadedEpisodes(ContentCard card) {
    if (!widget.dataSource.supportsDownloadedEpisodes) {
      _showUnavailable('Os episódios baixados');
      return;
    }
    showAppBottomSheet(context, (_) => _DownloadedEpisodesSheet(card: card));
  }

  void _showUnavailable(String feature) {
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

    return Scaffold(
      key: const ValueKey('canonical-library-surface'),
      // Fixo no tema escuro canônico, independente da identidade do canal —
      // mesmo princípio da Home, bottom bar e topbar.
      backgroundColor: AppChromeColors.background(context),
      // top:false — a tarja preta do AppTopBar precisa sangrar por baixo da
      // status bar; o próprio AppTopBar compensa o inset internamente.
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showTopBar) AppTopBar(onDtvTap: widget.onDtvTap),
            Expanded(
              child: ListView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 110),
                children: [
                  const _SectionTitle('Conteúdos favoritados'),
                  _FavoritesCoverflow(
                    watchlist: sections.favorites,
                    onOpenContent: _openContent,
                  ),
                  const SizedBox(height: 28),
                  const _SectionTitle('Shorts favoritados'),
                  _FavoriteShortsShelf(items: sections.favoriteShorts),
                  const SizedBox(height: 32),
                  const _SectionTitle('Continuar assistindo'),
                  _ContinueWatchingCoverflow(
                    entries: sections.continueWatching,
                    supportsPlayback:
                        widget.dataSource.supportsContentNavigation,
                    onOpenContent: _openContent,
                  ),
                  const SizedBox(height: 32),
                  const _SectionTitle('Baixados'),
                  _DownloadsCoverflow(
                    downloads: sections.downloads,
                    onOpenEpisodes: _openDownloadedEpisodes,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Conteúdo da antiga aba Biblioteca reutilizado dentro do Perfil.
///
/// Mantém as três fontes e ações originais sem criar uma segunda cópia dos
/// dados: favoritos, downloads e progresso continuam vindo da mesma
/// [LibraryDataSource] escopada pelo canal ativo.
class LibraryOverview extends ConsumerStatefulWidget {
  const LibraryOverview({
    super.key,
    this.dataSource = tvSimLibraryDataSource,
    this.horizontalPadding = 18,
    this.topTitleLeadingPadding = 0,
  });

  final LibraryDataSource dataSource;
  final double horizontalPadding;
  final double topTitleLeadingPadding;

  @override
  ConsumerState<LibraryOverview> createState() => _LibraryOverviewState();
}

class _LibraryOverviewState extends ConsumerState<LibraryOverview> {
  void _openContent(String contentId) {
    if (!widget.dataSource.supportsContentNavigation) {
      _showUnavailable('Este conteúdo');
      return;
    }
    context.push('${ContentDetailPage.routeName}/$contentId');
  }

  void _openDownloadedEpisodes(ContentCard card) {
    if (!widget.dataSource.supportsDownloadedEpisodes) {
      _showUnavailable('Os episódios baixados');
      return;
    }
    showAppBottomSheet(context, (_) => _DownloadedEpisodesSheet(card: card));
  }

  void _showUnavailable(String feature) {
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
    return Column(
      key: const ValueKey('profile-library-overview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Conteúdos favoritados',
          horizontalPadding:
              widget.horizontalPadding + widget.topTitleLeadingPadding,
        ),
        _FavoritesCoverflow(
          watchlist: sections.favorites,
          onOpenContent: _openContent,
          horizontalPadding: widget.horizontalPadding,
        ),
        const SizedBox(height: 28),
        _SectionTitle(
          'Shorts favoritados',
          horizontalPadding: widget.horizontalPadding,
        ),
        _FavoriteShortsShelf(
          items: sections.favoriteShorts,
          horizontalPadding: widget.horizontalPadding,
        ),
        const SizedBox(height: 28),
        _SectionTitle(
          'Continuar assistindo',
          horizontalPadding: widget.horizontalPadding,
        ),
        _ContinueWatchingCoverflow(
          entries: sections.continueWatching,
          supportsPlayback: widget.dataSource.supportsContentNavigation,
          onOpenContent: _openContent,
          horizontalPadding: widget.horizontalPadding,
        ),
        const SizedBox(height: 28),
        _SectionTitle('Baixados', horizontalPadding: widget.horizontalPadding),
        _DownloadsCoverflow(
          downloads: sections.downloads,
          onOpenEpisodes: _openDownloadedEpisodes,
          horizontalPadding: widget.horizontalPadding,
        ),
      ],
    );
  }
}

// ─── Título de seção ─────────────────────────────────────────────────────

/// Mais leve que o `headlineMedium` padrão do tema (32/w800) — nesta tela,
/// com seções empilhadas, o peso total ficava alto demais repetido tantas
/// vezes.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label, {this.horizontalPadding = 18});

  final String label;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 10),
      child: Text(
        label,
        // Fixo no tema escuro canônico, independente da identidade do canal;
        // segue o mesmo princípio da Home, bottom bar e topbar.
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppChromeColors.foreground(context),
        ),
      ),
    );
  }
}

// ─── Coverflow sobreposto (programas favoritos) ─────────────────────────────

class _FavoritesCoverflow extends ConsumerWidget {
  const _FavoritesCoverflow({
    required this.watchlist,
    required this.onOpenContent,
    this.horizontalPadding = 18,
  });

  final AsyncValue<List<WatchlistEntry>> watchlist;
  final ValueChanged<String> onOpenContent;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return watchlist.when(
      loading: () =>
          _FavoritesLoadingState(horizontalPadding: horizontalPadding),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(watchlistControllerProvider),
        child: const Text(
          'Não foi possível carregar os favoritos. Tentar novamente',
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return _FavoritesEmptyState(horizontalPadding: horizontalPadding);
        }
        return _PosterShelf<ContentCard>(
          cards: entries.map((entry) => entry.content).toList(),
          cardId: (card) => card.id,
          cardTitle: (card) => card.title,
          cardThumbnailUrl: (card) => card.thumbnailUrl,
          onTapCard: (card) => onOpenContent(card.id),
          horizontalPadding: horizontalPadding,
        );
      },
    );
  }
}

class _FavoriteShortsShelf extends ConsumerWidget {
  const _FavoriteShortsShelf({
    required this.items,
    this.horizontalPadding = 18,
  });

  final AsyncValue<List<ShortVideo>> items;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) => items.when(
    loading: () => _FavoritesLoadingState(horizontalPadding: horizontalPadding),
    error: (_, _) => TextButton(
      onPressed: () => ref.invalidate(favoriteShortsProvider),
      child: const Text(
        'Não foi possível carregar os Shorts. Tentar novamente',
      ),
    ),
    data: (shorts) => shorts.isEmpty
        ? Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Text(
              'Os Shorts que você favoritar no Explorar aparecem aqui.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppChromeColors.foreground(
                  context,
                ).withValues(alpha: 0.6),
                fontSize: 16,
              ),
            ),
          )
        : _PosterShelf<ShortVideo>(
            titleFontSize: 10,
            subtitleFontSize: 9,
            cards: shorts,
            cardId: (short) => short.id,
            cardTitle: (short) => short.title ?? 'Short',
            cardThumbnailUrl: (short) => short.thumbnailUrl ?? '',
            cardSubtitle: (short) => [
              if ((short.creator ?? '').isNotEmpty) short.creator!,
              if (short.durationSeconds > 0)
                '${short.durationSeconds ~/ 60}:${(short.durationSeconds % 60).toString().padLeft(2, '0')}',
            ].join(' · '),
            onTapCard: (short) =>
                context.push('${ShortDetailPage.routeName}/${short.id}'),
            keyPrefix: 'library-shorts',
            horizontalPadding: horizontalPadding,
          ),
  );
}

class _FavoritesLoadingState extends StatelessWidget {
  const _FavoritesLoadingState({this.horizontalPadding = 18});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: ChannelLayoutTokens.posterShelfHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        itemCount: 3,
        separatorBuilder: (_, _) =>
            const SizedBox(width: ChannelLayoutTokens.shelfCardSpacing),
        itemBuilder: (_, _) => SkeletonBox(
          width: ChannelLayoutTokens.posterCardWidth,
          height: ChannelLayoutTokens.posterCardHeight,
          borderRadius: ChannelLayoutTokens.posterCardRadius,
          dark: Theme.of(context).brightness == Brightness.dark,
        ),
      ),
    );
  }
}

class _FavoritesEmptyState extends StatelessWidget {
  const _FavoritesEmptyState({this.horizontalPadding = 18});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 112,
      margin: EdgeInsets.symmetric(horizontal: horizontalPadding),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.favorite_border_rounded,
            color: AppChromeColors.foreground(context),
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              'Você ainda não favoritou nenhum conteúdo.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Baixados (mesma prateleira vertical dos favoritos) ─────────────────────

class _DownloadsCoverflow extends StatelessWidget {
  const _DownloadsCoverflow({
    required this.downloads,
    required this.onOpenEpisodes,
    this.horizontalPadding = 18,
  });

  final AsyncValue<List<ContentCard>> downloads;
  final ValueChanged<ContentCard> onOpenEpisodes;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return downloads.when(
      loading: () =>
          _FavoritesLoadingState(horizontalPadding: horizontalPadding),
      error: (_, _) =>
          _DownloadsEmptyState(horizontalPadding: horizontalPadding),
      data: (cards) {
        if (cards.isEmpty) {
          return _DownloadsEmptyState(horizontalPadding: horizontalPadding);
        }
        return _PosterShelf<ContentCard>(
          cards: cards,
          cardId: (card) => card.id,
          cardTitle: (card) => card.title,
          cardThumbnailUrl: (card) => card.thumbnailUrl,
          onTapCard: onOpenEpisodes,
          keyPrefix: 'library-downloads',
          horizontalPadding: horizontalPadding,
        );
      },
    );
  }
}

class _DownloadsEmptyState extends StatelessWidget {
  const _DownloadsEmptyState({this.horizontalPadding = 18});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Text(
        'Nenhum download ainda. Toque em "Baixar" na página de um '
        'programa para assistir sem internet.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppChromeColors.foreground(context).withValues(alpha: 0.6),
          fontSize: 16,
        ),
      ),
    );
  }
}

// ─── Prateleira de pôsteres (mesma geometria da Home) ───────────────────────

class _PosterShelf<T> extends StatelessWidget {
  const _PosterShelf({
    required this.cards,
    required this.cardId,
    required this.cardTitle,
    required this.cardThumbnailUrl,
    required this.onTapCard,
    this.cardSubtitle,
    this.cardProgress,
    this.showTitle = true,
    this.titleFontSize = 12.5,
    this.subtitleFontSize = 10.5,
    this.keyPrefix = 'library-featured',
    this.horizontalPadding = 18,
  });

  final List<T> cards;
  final String Function(T card) cardId;
  final String Function(T card) cardTitle;
  final String Function(T card) cardThumbnailUrl;
  final String Function(T card)? cardSubtitle;
  final double? Function(T card)? cardProgress;
  final bool showTitle;
  final double titleFontSize;
  final double subtitleFontSize;
  final ValueChanged<T> onTapCard;
  final String keyPrefix;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ValueKey('$keyPrefix-carousel'),
      height: ChannelLayoutTokens.posterShelfHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        itemCount: cards.length,
        separatorBuilder: (_, _) =>
            const SizedBox(width: ChannelLayoutTokens.shelfCardSpacing),
        itemBuilder: (context, index) {
          final card = cards[index];
          final title = cardTitle(card);
          final subtitle = cardSubtitle?.call(card) ?? '';
          final progress = cardProgress?.call(card);

          return KeyedSubtree(
            key: ValueKey('$keyPrefix-card-${cardId(card)}'),
            child: Semantics(
              button: true,
              label: title,
              child: ChannelPosterCard(
                onTap: () => onTapCard(card),
                image: Stack(
                  fit: StackFit.expand,
                  children: [
                    CatalogArtwork(
                      url: cardThumbnailUrl(card),
                      width: ChannelLayoutTokens.posterCardWidth,
                      height: ChannelLayoutTokens.posterCardHeight,
                      title: title,
                    ),
                    if (cardSubtitle != null || cardProgress != null)
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xD9000000)],
                            stops: [0.46, 1],
                          ),
                        ),
                      ),
                    if (cardSubtitle != null || cardProgress != null)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showTitle)
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontSize: titleFontSize,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                    ),
                              ),
                            if (subtitle.isNotEmpty) ...[
                              if (showTitle) const SizedBox(height: 4),
                              Text(
                                subtitle,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: subtitleFontSize,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (progress != null) ...[
                              const SizedBox(height: 8),
                              AnimatedProgressBar(
                                value: progress,
                                backgroundColor: const Color(0xFF909090),
                                color: Colors.white,
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Continuar assistindo (mesma prateleira das demais seções) ──────────────

class _ContinueWatchingCoverflow extends StatelessWidget {
  const _ContinueWatchingCoverflow({
    required this.entries,
    required this.onOpenContent,
    this.supportsPlayback = true,
    this.horizontalPadding = 18,
  });

  final bool supportsPlayback;
  final AsyncValue<List<ProgressEntry>> entries;
  final ValueChanged<String> onOpenContent;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return entries.when(
      loading: () =>
          _FavoritesLoadingState(horizontalPadding: horizontalPadding),
      error: (error, _) => ProgressHistoryErrorView(
        error: error,
        buildCache: (cached) => _ContinueWatchingCoverflow(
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
        final visibleItems = items.take(8).toList(growable: false);
        return _PosterShelf<ProgressEntry>(
          showTitle: false,
          cards: visibleItems,
          cardId: (entry) => entry.contentId,
          cardTitle: (entry) => entry.title,
          cardThumbnailUrl: (entry) => entry.thumbnailUrl,
          cardSubtitle: (entry) => entry.displaySubtitle,
          cardProgress: (entry) =>
              entry.showProgress ? entry.progressPercent : null,
          onTapCard: (entry) {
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
          keyPrefix: 'library-continue',
          horizontalPadding: horizontalPadding,
        );
      },
    );
  }
}

// ─── Episódios baixados (sheet) ─────────────────────────────────────────────

/// Aberto ao tocar num pôster de "Baixados" — lista os episódios que ainda
/// não foram removidos do programa.
class _DownloadedEpisodesSheet extends ConsumerWidget {
  const _DownloadedEpisodesSheet({required this.card});

  final ContentCard card;

  Future<void> _removeAll(
    BuildContext context,
    List<OfflineDownload> items,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text(
          'Remover todos os downloads?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Os ${items.length} itens baixados de "${card.title}" '
          'vão ser apagados deste aparelho.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remover tudo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await OfflineDownloads.instance.remove(items);
    if (!context.mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(offlineDownloadsProvider);
    final items = OfflineDownloads.instance.forContent(card.id);
    final multiSeason =
        items.map((item) => item.seasonNumber).toSet().length > 1;

    return AppBottomSheetShell(
      header: Row(
        children: [
          Icon(
            Icons.download_done_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Baixados — ${card.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Text(
                'Nenhum episódio baixado ainda.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.66),
                  fontSize: 15,
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _removeAll(context, items),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF6B6B),
                      ),
                      icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                      label: const Text('Deletar tudo'),
                    ),
                  ),
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _DownloadedEpisodeRow(
                        item: item,
                        label: item.episodeNumber == null
                            ? null
                            : multiSeason
                            ? 'T${item.seasonNumber ?? 1} E${item.episodeNumber}'
                            : 'E${item.episodeNumber}',
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _DownloadedEpisodeRow extends StatelessWidget {
  const _DownloadedEpisodeRow({required this.item, required this.label});

  final OfflineDownload item;
  final String? label;

  String get _title =>
      label == null ? item.contentTitle : '$label · ${item.episodeTitle ?? ''}';

  void _open(BuildContext context) {
    if (!item.isCompleted) return;
    final location = Uri(
      path: '${PlayerPage.routeName}/${item.contentId}',
      queryParameters: item.episodeId == null
          ? null
          : {'episodeId': item.episodeId},
    );
    context.push(
      location.toString(),
      extra: PlayerRouteArgs(
        contentTitle: item.contentTitle,
        episodeTitle: label == null ? null : '$label • ${item.episodeTitle}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(
      color: Colors.white.withValues(alpha: 0.6),
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    final size = item.bytes > 0
        ? ' · ${OfflineDownloadSettings.formatSize((item.bytes / 1000000).round())}'
        : '';
    final minutes = item.durationMinutes == null
        ? ''
        : ' · ${item.durationMinutes} min';
    final Widget status = switch (item.state) {
      OfflineDownloadState.completed => Row(
        children: [
          Icon(
            Icons.download_done_rounded,
            size: 14,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 4),
          Flexible(child: Text('Baixado$minutes$size', style: muted)),
        ],
      ),
      OfflineDownloadState.failed => Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Falhou · toque em ⋮ para tentar de novo',
              style: muted,
            ),
          ),
        ],
      ),
      // Um episódio por vez: os demais aguardam sem barra.
      OfflineDownloadState.queued => Text('Na fila', style: muted),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Baixando · ${(item.progress * 100).floor()}%', style: muted),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: item.totalSegments == 0 ? null : item.progress,
            minHeight: 3,
            color: Colors.white,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
          ),
        ],
      ),
    };

    return InkWell(
      onTap: item.isCompleted ? () => _open(context) : null,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CatalogArtwork(
                url: item.posterUrl,
                width: 62,
                height: 88,
                title: item.contentTitle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  status,
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<void>(
                  tooltip: 'Mais opções',
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: Colors.white.withValues(alpha: 0.7),
                    size: 20,
                  ),
                  color: theme.colorScheme.surface,
                  itemBuilder: (context) => [
                    if (item.state == OfflineDownloadState.failed)
                      PopupMenuItem<void>(
                        onTap: () => OfflineDownloads.instance.retry(item),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.refresh_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Text('Tentar novamente'),
                          ],
                        ),
                      ),
                    PopupMenuItem<void>(
                      onTap: () => OfflineDownloads.instance.remove([item]),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            item.isCompleted
                                ? 'Remover download'
                                : 'Cancelar download',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (item.isCompleted) ...[
                  const SizedBox(height: 4),
                  Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white.withValues(alpha: 0.85),
                    size: 28,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
