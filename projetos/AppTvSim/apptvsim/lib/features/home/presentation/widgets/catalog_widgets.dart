import 'dart:ui' show ImageFilter;

import 'temporary_program_cover.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';

import '../../data/models/content_card.dart';
import '../../data/models/temporary_program_artwork.dart';

enum CarouselSectionVariant { standard, topTen }

// ─── Carousel Section ─────────────────────────────────────────────────────────

class CarouselSection extends StatelessWidget {
  const CarouselSection({
    super.key,
    required this.title,
    required this.data,
    this.variant = CarouselSectionVariant.standard,
    this.onSeeAll,
    this.onCardTap,
    this.preserveWhenUnavailable = false,
  });

  final String title;
  final AsyncValue<List<ContentCard>> data;
  final CarouselSectionVariant variant;
  final VoidCallback? onSeeAll;
  final ValueChanged<ContentCard>? onCardTap;
  final bool preserveWhenUnavailable;

  static const double _cardWidth = ChannelLayoutTokens.posterCardWidth;
  static const double _cardHeight = ChannelLayoutTokens.posterCardHeight;
  static const double _listHeight = ChannelLayoutTokens.posterShelfHeight;
  static const double _topTenListHeight = ChannelLayoutTokens.topTenShelfHeight;

  @override
  Widget build(BuildContext context) {
    final resolvedTitle = variant == CarouselSectionVariant.topTen
        ? 'TOP 10'
        : title;
    return data.when(
      loading: () => _CarouselSkeleton(title: resolvedTitle, variant: variant),
      error: (_, _) => preserveWhenUnavailable
          ? ChannelContentShelfPlaceholder(
              title: resolvedTitle,
              height: _height,
              titleVariant: variant == CarouselSectionVariant.topTen
                  ? ChannelShelfTitleVariant.topTen
                  : ChannelShelfTitleVariant.standard,
            )
          : const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) {
          return preserveWhenUnavailable
              ? ChannelContentShelfPlaceholder(
                  title: resolvedTitle,
                  height: _height,
                  titleVariant: variant == CarouselSectionVariant.topTen
                      ? ChannelShelfTitleVariant.topTen
                      : ChannelShelfTitleVariant.standard,
                )
              : const SizedBox.shrink();
        }
        return _CarouselLoaded(
          title: resolvedTitle,
          items: items,
          variant: variant,
          onSeeAll: onSeeAll,
          onCardTap: onCardTap,
        );
      },
    );
  }

  double get _height => variant == CarouselSectionVariant.topTen
      ? _topTenListHeight
      : _listHeight;
}

class _CarouselLoaded extends StatelessWidget {
  const _CarouselLoaded({
    required this.title,
    required this.items,
    required this.variant,
    this.onSeeAll,
    this.onCardTap,
  });

  final String title;
  final List<ContentCard> items;
  final CarouselSectionVariant variant;
  final VoidCallback? onSeeAll;
  final ValueChanged<ContentCard>? onCardTap;

  static const double _listHeight = CarouselSection._listHeight;
  static const double _topTenListHeight = CarouselSection._topTenListHeight;

  @override
  Widget build(BuildContext context) {
    return ChannelContentShelf(
      title: title,
      height: variant == CarouselSectionVariant.topTen
          ? _topTenListHeight
          : _listHeight,
      itemCount: items.length,
      onSeeAll: onSeeAll,
      itemSpacing: variant == CarouselSectionVariant.topTen
          ? ChannelLayoutTokens.topTenCardSpacing
          : ChannelLayoutTokens.shelfCardSpacing,
      titleVariant: variant == CarouselSectionVariant.topTen
          ? ChannelShelfTitleVariant.topTen
          : ChannelShelfTitleVariant.standard,
      itemBuilder: (_, i) => variant == CarouselSectionVariant.topTen
          ? TopTenCardWidget(
              rank: i + 1,
              card: items[i],
              onTap: onCardTap == null ? null : () => onCardTap!(items[i]),
            )
          : ContentCardWidget(
              card: items[i],
              onTap: onCardTap == null ? null : () => onCardTap!(items[i]),
            ),
    );
  }
}

class _CarouselSkeleton extends StatelessWidget {
  const _CarouselSkeleton({required this.title, required this.variant});

  final String title;
  final CarouselSectionVariant variant;

  static const double _cardWidth = CarouselSection._cardWidth;
  static const double _cardHeight = CarouselSection._cardHeight;
  static const double _listHeight = CarouselSection._listHeight;

  @override
  Widget build(BuildContext context) {
    return ChannelContentShelf(
      title: title,
      height: variant == CarouselSectionVariant.topTen
          ? ChannelLayoutTokens.topTenShelfHeight
          : _listHeight,
      itemCount: 5,
      itemSpacing: variant == CarouselSectionVariant.topTen
          ? ChannelLayoutTokens.topTenCardSpacing
          : ChannelLayoutTokens.shelfCardSpacing,
      titleVariant: variant == CarouselSectionVariant.topTen
          ? ChannelShelfTitleVariant.topTen
          : ChannelShelfTitleVariant.standard,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (_, index) => variant == CarouselSectionVariant.topTen
          ? ChannelTopTenCard(
              rank: index + 1,
              image: const SkeletonCard(
                width: ChannelLayoutTokens.topTenPosterWidth,
                height: ChannelLayoutTokens.topTenPosterHeight,
              ),
            )
          : SkeletonCard(width: _cardWidth, height: _cardHeight),
    );
  }
}

// ─── Catalog shelf ───────────────────────────────────────────────────────────

/// Nome preservado para compatibilidade com os chamadores existentes.
/// Visualmente, esta seção é uma única prateleira horizontal: nenhuma
/// categoria pode quebrar seus cards em uma segunda linha.
class GridSection extends StatelessWidget {
  const GridSection({
    super.key,
    required this.title,
    required this.data,
    this.visibleItemCount,
    this.repeatToFill = false,
    this.onSeeAll,
    this.onCardTap,
  });

  final String title;
  final AsyncValue<List<ContentCard>> data;
  final int? visibleItemCount;
  final bool repeatToFill;
  final VoidCallback? onSeeAll;
  final ValueChanged<ContentCard>? onCardTap;

  @override
  Widget build(BuildContext context) {
    return data.when(
      loading: () =>
          _GridSkeleton(title: title, itemCount: visibleItemCount ?? 5),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return _GridLoaded(
          title: title,
          items: items,
          visibleItemCount: visibleItemCount,
          repeatToFill: repeatToFill,
          onSeeAll: onSeeAll,
          onCardTap: onCardTap,
        );
      },
    );
  }
}

class _GridLoaded extends StatelessWidget {
  const _GridLoaded({
    required this.title,
    required this.items,
    required this.visibleItemCount,
    required this.repeatToFill,
    this.onSeeAll,
    this.onCardTap,
  });

  final String title;
  final List<ContentCard> items;
  final int? visibleItemCount;
  final bool repeatToFill;
  final VoidCallback? onSeeAll;
  final ValueChanged<ContentCard>? onCardTap;

  @override
  Widget build(BuildContext context) {
    final visibleItems = _visibleShelfItems(
      items,
      visibleItemCount: visibleItemCount,
      repeatToFill: repeatToFill,
    );

    return ChannelContentShelf(
      title: title,
      height: ChannelLayoutTokens.posterShelfHeight,
      itemCount: visibleItems.length,
      onSeeAll: onSeeAll,
      itemBuilder: (_, index) => ContentCardWidget(
        card: visibleItems[index],
        onTap: onCardTap == null ? null : () => onCardTap!(visibleItems[index]),
      ),
    );
  }
}

List<ContentCard> _visibleShelfItems(
  List<ContentCard> items, {
  required int? visibleItemCount,
  required bool repeatToFill,
}) {
  if (items.isEmpty) return const [];
  final targetCount = visibleItemCount ?? items.length;
  if (targetCount <= 0) return const [];
  if (!repeatToFill || items.length >= targetCount) {
    return items.take(targetCount).toList(growable: false);
  }
  return List.generate(
    targetCount,
    (index) => items[index % items.length],
    growable: false,
  );
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton({required this.title, required this.itemCount});

  final String title;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ChannelContentShelf(
      title: title,
      height: ChannelLayoutTokens.posterShelfHeight,
      itemCount: itemCount,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (_, _) => const SkeletonCard(
        width: ChannelLayoutTokens.posterCardWidth,
        height: ChannelLayoutTokens.posterCardHeight,
      ),
    );
  }
}

// ─── Content Card ─────────────────────────────────────────────────────────────

class ContentCardWidget extends StatefulWidget {
  const ContentCardWidget({super.key, required this.card, this.onTap});

  final ContentCard card;
  final VoidCallback? onTap;

  @override
  State<ContentCardWidget> createState() => _ContentCardWidgetState();
}

class _ContentCardWidgetState extends State<ContentCardWidget> {
  OverlayEntry? _overlayEntry;
  VideoPlayerController? _videoController;
  bool _previewActive = false;

  Future<void> _showPreview(LongPressStartDetails _) async {
    final url = widget.card.previewUrl;
    if (url == null || url.isEmpty || !mounted) return;

    _previewActive = true;

    final renderBox = context.findRenderObject() as RenderBox;
    final cardOffset = renderBox.localToGlobal(Offset.zero);

    final controller = url.startsWith('asset:')
        ? VideoPlayerController.asset(url.substring(6))
        : VideoPlayerController.networkUrl(
            Uri.parse(ApiConfig.resolveMediaUrl(url)),
            httpHeaders: ApiConfig.videoRequestHeaders,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
    _videoController = controller;

    _overlayEntry = OverlayEntry(
      builder: (_) => _VideoPreviewOverlay(
        controller: controller,
        cardOffset: cardOffset,
        cardWidth: ChannelLayoutTokens.posterCardWidth,
        cardHeight: ChannelLayoutTokens.posterCardHeight,
        thumbnailUrl: widget.card.thumbnailUrl,
        title: widget.card.title,
      ),
    );

    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);

    try {
      await controller.initialize();
      if (!_previewActive || !mounted) {
        controller.dispose();
        return;
      }
      await controller.setVolume(0);
      await controller.setLooping(true);
      await controller.play();
    } catch (_) {
      _dismissPreview();
    }
  }

  void _dismissPreview() {
    _previewActive = false;
    _overlayEntry?.remove();
    _overlayEntry = null;
    _videoController?.dispose();
    _videoController = null;
  }

  @override
  void dispose() {
    _dismissPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChannelPosterCard(
      onTap: widget.card.supportsNavigation ? widget.onTap : null,
      onLongPressStart: widget.card.previewUrl != null ? _showPreview : null,
      onLongPressEnd: widget.card.previewUrl != null
          ? (_) => _dismissPreview()
          : null,
      onLongPressCancel: widget.card.previewUrl != null
          ? _dismissPreview
          : null,
      image: CatalogArtwork(
        url: widget.card.thumbnailUrl,
        width: ChannelLayoutTokens.posterCardWidth,
        height: ChannelLayoutTokens.posterCardHeight,
        title: widget.card.title,
      ),
    );
  }
}

class _VideoPreviewOverlay extends StatefulWidget {
  const _VideoPreviewOverlay({
    required this.controller,
    required this.cardOffset,
    required this.cardWidth,
    required this.cardHeight,
    required this.thumbnailUrl,
    required this.title,
  });

  final VideoPlayerController controller;
  final Offset cardOffset;
  final double cardWidth;
  final double cardHeight;
  final String thumbnailUrl;
  final String title;

  @override
  State<_VideoPreviewOverlay> createState() => _VideoPreviewOverlayState();
}

class _VideoPreviewOverlayState extends State<_VideoPreviewOverlay> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    const hPad = 16.0;
    const vPad = 24.0;
    final w = widget.cardWidth + hPad * 2;
    final h = widget.cardHeight + vPad * 2;

    final left = (widget.cardOffset.dx - hPad).clamp(8.0, screen.width - w - 8);
    final top = (widget.cardOffset.dy - vPad).clamp(8.0, screen.height - h - 8);

    final isReady = widget.controller.value.isInitialized;

    return Positioned(
      left: left,
      top: top,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              ChannelLayoutTokens.carouselCardRadius,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0xB3000000),
                blurRadius: 32,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              ChannelLayoutTokens.carouselCardRadius,
            ),
            child: isReady
                ? VideoPlayer(widget.controller)
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      CatalogArtwork(
                        url: widget.thumbnailUrl,
                        width: w,
                        height: h,
                        title: widget.title,
                      ),
                      const ColoredBox(color: Color(0x55000000)),
                      const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class TopTenCardWidget extends StatelessWidget {
  const TopTenCardWidget({
    super.key,
    required this.rank,
    required this.card,
    this.onTap,
  });

  final int rank;
  final ContentCard card;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ChannelTopTenCard(
      rank: rank,
      onTap: card.supportsNavigation ? onTap : null,
      metadata: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              card.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppChromeColors.foreground(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              [
                if (card.rating?.isNotEmpty ?? false) card.rating!,
                card.isSeriesLike
                    ? 'Série'
                    : card.type == 'doc'
                    ? 'Documentário'
                    : 'Filme',
                if (card.releaseYear > 0) '${card.releaseYear}',
                if (card.durationMinutes != null) '${card.durationMinutes} min',
                if (card.genres.isNotEmpty) card.genres.first,
              ].join('  •  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppChromeColors.foreground(
                  context,
                ).withValues(alpha: .65),
                fontSize: 11,
                letterSpacing: .1,
              ),
            ),
          ],
        ),
      ),
      image: CatalogArtwork(
        url: card.landscapeUrl,
        alignment: Alignment(
          0,
          TemporaryProgramArtwork.landscapeCropY(card.landscapeUrl),
        ),
        width: ChannelLayoutTokens.topTenPosterWidth,
        height: ChannelLayoutTokens.topTenPosterHeight,
        title: card.title,
      ),
    );
  }
}

// ─── Thumbnail Image ──────────────────────────────────────────────────────────
// Handles both local assets (url prefixed with "asset:") and network URLs.

class CatalogArtwork extends StatelessWidget {
  const CatalogArtwork({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    required this.title,
    this.alignment = Alignment.center,
    this.fit = BoxFit.cover,
  });

  final String url;
  final double width;
  final double height;
  final String title;
  final Alignment alignment;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('sample-cover:')) {
      return TemporaryProgramCover(
        jerusa: url == 'sample-cover:jerusa',
        width: width,
        height: height,
      );
    }
    if (url.isEmpty) {
      return _FallbackThumbnail(width: width, height: height, title: title);
    }
    if (url.startsWith('asset:')) {
      return Image.asset(
        url.substring(6),
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
      );
    }
    final resolvedUrl = ApiConfig.resolveMediaUrl(url);
    final officialHorizontal = url.contains('capas-oficiais/horizontais/');
    final image = CachedNetworkImage(
      imageUrl: resolvedUrl,
      width: width,
      height: height,
      fit: officialHorizontal && height > width ? BoxFit.fitWidth : fit,
      alignment: alignment,
      placeholder: (_, _) => SkeletonCard(width: width, height: height),
      errorWidget: (_, _, _) =>
          _FallbackThumbnail(width: width, height: height, title: title),
    );
    if (!officialHorizontal || height <= width) return image;
    // Capa horizontal em card vertical: o fundo é a própria capa ampliada e
    // desfocada (preenche o card todo) e por cima vai a capa inteira, sem
    // cortar o logotipo/título.
    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 14,
                sigmaY: 14,
                tileMode: TileMode.clamp,
              ),
              child: CachedNetworkImage(
                imageUrl: resolvedUrl,
                width: width,
                height: height,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const ColoredBox(color: Color(0x59000000)),
            Center(child: image),
          ],
        ),
      ),
    );
  }
}

class _FallbackThumbnail extends StatelessWidget {
  const _FallbackThumbnail({
    required this.width,
    required this.height,
    required this.title,
  });

  final double width;
  final double height;
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: cs.surface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(10),
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 3,
        style: TextStyle(
          color: cs.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ─── Skeleton Card ────────────────────────────────────────────────────────────

class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(
          ChannelLayoutTokens.carouselCardRadius,
        ),
      ),
    );
  }
}
