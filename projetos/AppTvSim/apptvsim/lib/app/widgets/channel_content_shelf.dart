import 'package:flutter/material.dart';

import '../theme/app_chrome_colors.dart';
import '../theme/channel_appearance.dart';

enum ChannelShelfTitleVariant { standard, topTen }

/// Estrutura canônica de uma prateleira horizontal da Home.
class ChannelContentShelf extends StatelessWidget {
  const ChannelContentShelf({
    super.key,
    required this.title,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.onSeeAll,
    this.itemSpacing = ChannelLayoutTokens.shelfCardSpacing,
    this.bottomSpacing = ChannelLayoutTokens.sectionSpacing,
    this.physics = const ClampingScrollPhysics(),
    this.titleVariant = ChannelShelfTitleVariant.standard,
  });

  final String title;
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback? onSeeAll;
  final double itemSpacing;
  final double bottomSpacing;
  final ScrollPhysics physics;
  final ChannelShelfTitleVariant titleVariant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTopTen = titleVariant == ChannelShelfTitleVariant.topTen;
    final titleStyle = theme.textTheme.headlineMedium?.copyWith(
      fontSize: ChannelLayoutTokens.shelfTitleSize,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.1,
      color: AppChromeColors.foreground(context).withValues(alpha: 0.75),
    );
    return Padding(
      padding: EdgeInsets.only(
        top: isTopTen ? ChannelLayoutTokens.topTenTopSpacing : 0,
        bottom: bottomSpacing,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              ChannelLayoutTokens.shelfHorizontalPadding,
              0,
              ChannelLayoutTokens.shelfHorizontalPadding,
              isTopTen
                  ? ChannelLayoutTokens.topTenTitleBottomSpacing
                  : ChannelLayoutTokens.shelfTitleBottomSpacing,
            ),
            child: Row(
              children: [
                Expanded(
                  child: isTopTen
                      ? Semantics(
                          header: true,
                          label: 'TOP 10',
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Image.asset(
                              ChannelLayoutTokens.topTenTitleAsset,
                              key: const ValueKey('channel-top-ten-title'),
                              height: ChannelLayoutTokens.topTenTitleHeight,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              excludeFromSemantics: true,
                            ),
                          ),
                        )
                      : Text(title, style: titleStyle),
                ),
                if (onSeeAll != null && !isTopTen)
                  Semantics(
                    button: true,
                    label: 'Ver mais de $title',
                    child: IconButton(
                      key: const ValueKey('channel-shelf-see-all'),
                      onPressed: onSeeAll,
                      tooltip: 'Ver mais',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        // Ação de expansão da prateleira faz parte do chrome
                        // compartilhado, não da identidade cromática do canal.
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: height,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: ChannelLayoutTokens.shelfHorizontalPadding,
              ),
              scrollDirection: Axis.horizontal,
              physics: physics,
              clipBehavior: Clip.none,
              itemCount: itemCount,
              separatorBuilder: (_, _) => SizedBox(width: itemSpacing),
              itemBuilder: itemBuilder,
            ),
          ),
        ],
      ),
    );
  }
}

/// Preserva a posição de uma prateleira obrigatória quando sua fonte está
/// vazia ou indisponível. Seções opcionais podem continuar ocultas.
class ChannelContentShelfPlaceholder extends StatelessWidget {
  const ChannelContentShelfPlaceholder({
    super.key,
    required this.title,
    required this.height,
    this.message = 'Conteúdo temporariamente indisponível',
    this.titleVariant = ChannelShelfTitleVariant.standard,
  });

  final String title;
  final double height;
  final String message;
  final ChannelShelfTitleVariant titleVariant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardBorder = _channelCardBorder(context);
    return ChannelContentShelf(
      title: title,
      titleVariant: titleVariant,
      height: height,
      itemCount: 1,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) => Container(
        key: const ValueKey('channel-required-shelf-placeholder'),
        width: 286,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(
            ChannelLayoutTokens.carouselCardRadius,
          ),
          border: Border.all(color: cardBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pôster compartilhado. A fonte da imagem continua sendo responsabilidade do
/// canal, mas geometria e interação são fixas.
class ChannelPosterCard extends StatefulWidget {
  const ChannelPosterCard({
    super.key,
    required this.image,
    this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.onLongPressCancel,
  });

  final Widget image;
  final VoidCallback? onTap;
  final GestureLongPressStartCallback? onLongPressStart;
  final GestureLongPressEndCallback? onLongPressEnd;
  final VoidCallback? onLongPressCancel;

  @override
  State<ChannelPosterCard> createState() => _ChannelPosterCardState();
}

class _ChannelPosterCardState extends State<ChannelPosterCard> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _isActive => _hovered || _pressed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedScale(
          scale: _isActive ? 1.07 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: GestureDetector(
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onTap,
            onLongPressStart: widget.onLongPressStart,
            onLongPressEnd: widget.onLongPressEnd,
            onLongPressCancel: widget.onLongPressCancel,
            child: SizedBox(
              key: const ValueKey('channel-poster-card'),
              width: ChannelLayoutTokens.posterCardWidth,
              height: ChannelLayoutTokens.posterCardHeight,
              child: ClipRRect(
                key: const ValueKey('channel-poster-card-clip'),
                borderRadius: BorderRadius.circular(
                  ChannelLayoutTokens.carouselCardRadius,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    widget.image,
                    AnimatedOpacity(
                      opacity: _isActive ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: const Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [Color(0xCC000000), Colors.transparent],
                                stops: [0, 0.6],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card numerado da prateleira Top 10.
class ChannelTopTenCard extends StatefulWidget {
  const ChannelTopTenCard({
    super.key,
    required this.rank,
    required this.image,
    this.onTap,
    this.metadata,
  }) : assert(rank >= 1 && rank <= 10);

  final int rank;
  final Widget image;
  final VoidCallback? onTap;
  final Widget? metadata;

  @override
  State<ChannelTopTenCard> createState() => _ChannelTopTenCardState();
}

class _ChannelTopTenCardState extends State<ChannelTopTenCard> {
  bool _hovered = false;
  bool _pressed = false;

  bool get _isActive => _hovered || _pressed;

  @override
  Widget build(BuildContext context) {
    final double rankWidth = widget.rank < 10
        ? ChannelLayoutTokens.topTenRankSingleDigitWidth
        : ChannelLayoutTokens.topTenRankDoubleDigitWidth;
    final double cardWidth = widget.rank < 10
        ? ChannelLayoutTokens.topTenCardWidth
        : ChannelLayoutTokens.topTenDoubleDigitCardWidth;
    final double posterLeft = widget.rank < 10
        ? ChannelLayoutTokens.topTenPosterLeftOffset
        : ChannelLayoutTokens.topTenDoubleDigitPosterLeftOffset;
    final rankAsset = ChannelLayoutTokens.topTenRankAssets[widget.rank - 1];
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _isActive ? 1.07 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: SizedBox(
            key: const ValueKey('channel-top-ten-card'),
            width: cardWidth,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -2,
                  bottom: ChannelLayoutTokens.topTenRankBottomOffset,
                  child: Semantics(
                    label: 'Posição ${widget.rank}',
                    child: Image.asset(
                      rankAsset,
                      key: const ValueKey('channel-top-ten-rank'),
                      width: rankWidth,
                      height: ChannelLayoutTokens.topTenRankHeight,
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomLeft,
                      filterQuality: FilterQuality.high,
                      cacheWidth: widget.rank < 10 ? 280 : 420,
                      cacheHeight: 280,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                Positioned(
                  left: posterLeft,
                  bottom: ChannelLayoutTokens.topTenMetadataHeight,
                  child: SizedBox(
                    width: ChannelLayoutTokens.topTenPosterWidth,
                    height: ChannelLayoutTokens.topTenPosterHeight,
                    child: DecoratedBox(
                      key: const ValueKey('channel-top-ten-image-shadow'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          ChannelLayoutTokens.carouselCardRadius,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x99000000),
                            blurRadius: 8,
                            spreadRadius: 2,
                            offset: Offset(0, 3),
                          ),
                          BoxShadow(
                            color: Color(0xE6000000),
                            blurRadius: 20,
                            spreadRadius: 5,
                            offset: Offset(-10, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          ChannelLayoutTokens.carouselCardRadius,
                        ),
                        child: widget.image,
                      ),
                    ),
                  ),
                ),
                if (widget.metadata != null)
                  Positioned(
                    left: posterLeft,
                    right: 0,
                    bottom: 0,
                    height: ChannelLayoutTokens.topTenMetadataHeight,
                    child: widget.metadata!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Card horizontal usado por “Continue assistindo”.
class ChannelContinueCard extends StatelessWidget {
  const ChannelContinueCard({
    super.key,
    required this.title,
    required this.progress,
    required this.image,
    this.onTap,
    this.showProgress = true,
    this.subtitle = '',
  });

  final String title;
  final double progress;
  final bool showProgress;
  final String subtitle;
  final Widget image;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('channel-continue-card'),
      width: ChannelLayoutTokens.continueCardWidth,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(
            ChannelLayoutTokens.carouselCardRadius,
          ),
          child: Ink(
            key: const ValueKey('channel-continue-card-surface'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                ChannelLayoutTokens.carouselCardRadius,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                ChannelLayoutTokens.carouselCardRadius,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xF0000000)],
                        stops: [0.28, 1],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: ChannelLayoutTokens.continueCardTitleSize,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        if (showProgress) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: progress.clamp(0, 1),
                            minHeight: 3,
                            borderRadius: BorderRadius.circular(99),
                            backgroundColor:
                                AppChromeColors.watchedProgressTrack,
                            color: AppChromeColors.watchedProgress,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Borda dos cards de carrossel: um tom da cor primária do canal misturado
/// com o fundo do modo ativo (não a cor cheia) — carrega a identidade da
/// marca sem o contraste forte que a cor plena teria contra o fundo.
Color _channelCardBorder(BuildContext context) {
  final appearance = Theme.of(context).extension<ChannelAppearance>();
  final primary = appearance?.primary ?? Theme.of(context).colorScheme.primary;
  return Color.lerp(primary, AppChromeColors.background(context), 0.7)!;
}
