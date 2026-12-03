import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../network/api_config.dart';
import '../theme/app_chrome_colors.dart';
import '../theme/channel_appearance.dart';
import 'skeleton.dart';
import 'content_rating_badge.dart';
import 'title_artwork_image.dart';

/// Conteúdo declarativo exibido pelo hero compartilhado dos canais.
///
/// A identidade visual vem do tema. Estes campos descrevem apenas o conteúdo,
/// impedindo que cada tenant recrie a estrutura do hero.
@immutable
class ChannelHeroItem {
  const ChannelHeroItem({
    required this.id,
    required this.title,
    required this.subtitle,
    this.rating,
    this.badgeLabel,
    this.primaryActionLabel,
    this.synopsis,
    this.matchPercentage = 96,
    this.qualityLabel = 'HD',
    this.titleArtworkSource,
    this.titleEmbeddedInImage = false,
    this.previewUrl,
  }) : assert(
         titleArtworkSource == null || !titleEmbeddedInImage,
         'Use arte de título separada ou incorporada, nunca ambas.',
       );

  final String id;
  final String title;
  final String subtitle;
  final String? rating;
  final String? badgeLabel;
  final String? primaryActionLabel;
  final String? synopsis;
  final int? matchPercentage;
  final String qualityLabel;

  String get resolvedSynopsis {
    final value = synopsis?.trim();
    if (value != null && value.isNotEmpty) return value;
    return 'Assista a $title na TV Sim Brasil.';
  }

  /// URL temporária do vídeo usado como preview. Quando ausente ou inválida,
  /// o hero permanece integralmente na imagem fornecida por [imageBuilder].
  final String? previewUrl;

  /// Wordmark transparente criado para o programa. Aceita asset local ou URL.
  /// Quando ausente, o componente usa o título textual canônico.
  final String? titleArtworkSource;

  /// Use quando o título já faz parte da arte principal do hero.
  final bool titleEmbeddedInImage;
}

typedef ChannelHeroImageBuilder =
    Widget Function(BuildContext context, ChannelHeroItem item);

/// Injeção usada por testes e por players alternativos. O builder deve chamar
/// [onReady] quando o primeiro frame estiver pronto ou [onUnavailable] se não
/// conseguir reproduzir; o carrossel controla o delay e a duração configurada.
typedef ChannelHeroPreviewBuilder =
    Widget Function(
      BuildContext context,
      ChannelHeroItem item,
      VoidCallback onReady,
      VoidCallback onUnavailable,
    );

/// Hero canônico derivado da Home da TV Sim Brasil.
///
/// Proporção, full-bleed, gradiente, tipografia, classificação, autoplay e
/// indicadores são estruturais. O tenant fornece somente conteúdo e imagem.
class ChannelHeroCarousel extends StatefulWidget {
  const ChannelHeroCarousel({
    super.key,
    required this.items,
    required this.imageBuilder,
    this.onItemTap,
    this.onPrimaryAction,
    this.enablePrimaryAction = false,
    this.autoPlayInterval = const Duration(seconds: 5),
    this.previewDelay = const Duration(seconds: 3),
    this.previewDuration = const Duration(seconds: 8),
    this.postPreviewDwell = const Duration(seconds: 3),
    this.previewInitializationTimeout = const Duration(seconds: 3),
    this.previewBuilder,
    this.maxItems = 6,
  });

  final List<ChannelHeroItem> items;
  final ChannelHeroImageBuilder imageBuilder;
  final ValueChanged<ChannelHeroItem>? onItemTap;
  final ValueChanged<ChannelHeroItem>? onPrimaryAction;

  /// Feature flag explícita. Mesmo que o conteúdo tenha um rótulo de ação, o
  /// botão só aparece quando o canal habilita esta opção.
  final bool enablePrimaryAction;
  final Duration autoPlayInterval;
  final Duration previewDelay;
  final Duration previewDuration;
  final Duration postPreviewDwell;
  final Duration previewInitializationTimeout;
  final ChannelHeroPreviewBuilder? previewBuilder;
  final int maxItems;

  @override
  State<ChannelHeroCarousel> createState() => _ChannelHeroCarouselState();
}

class _ChannelHeroCarouselState extends State<ChannelHeroCarousel> {
  int _current = 0;
  late int _pageIndex;
  late final PageController _pageController;
  Timer? _autoSlideTimer;

  List<ChannelHeroItem> get _items =>
      widget.items.take(widget.maxItems).toList(growable: false);

  @override
  void initState() {
    super.initState();
    final total = _items.length;
    _pageIndex = total > 1 ? total * 1000 : 0;
    _pageController = PageController(
      initialPage: _pageIndex,
      viewportFraction: ChannelLayoutTokens.heroViewportFraction,
    );
    _restartAutoSlide();
  }

  @override
  void didUpdateWidget(covariant ChannelHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final total = _items.length;
    if (total == 0) {
      _current = 0;
    } else if (_current >= total) {
      _current = total - 1;
    }
    final oldTotal = oldWidget.items.take(oldWidget.maxItems).length;
    if (total > 0 && total != oldTotal) {
      _pageIndex = total > 1 ? total * 1000 + _current : 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(_pageIndex);
        }
      });
    }
    if (oldWidget.items != widget.items ||
        oldWidget.autoPlayInterval != widget.autoPlayInterval ||
        oldWidget.previewDelay != widget.previewDelay ||
        oldWidget.previewDuration != widget.previewDuration ||
        oldWidget.postPreviewDwell != widget.postPreviewDwell ||
        oldWidget.previewInitializationTimeout !=
            widget.previewInitializationTimeout) {
      _restartAutoSlide();
    }
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _restartAutoSlide() {
    _autoSlideTimer?.cancel();
    if (_items.length <= 1) return;

    final current = _current.clamp(0, _items.length - 1);
    final previewUrl = _items[current].previewUrl?.trim();
    final interval = previewUrl == null || previewUrl.isEmpty
        ? widget.autoPlayInterval
        : widget.previewDelay +
              widget.previewInitializationTimeout +
              widget.previewDuration +
              widget.postPreviewDwell;

    _scheduleNextSlide(interval);
  }

  void _scheduleNextSlide(Duration interval) {
    _autoSlideTimer?.cancel();
    if (_items.length <= 1) return;
    _autoSlideTimer = Timer(interval, () {
      if (!mounted || !_pageController.hasClients) return;
      final total = _items.length;
      if (total <= 1) return;
      _pageController.animateToPage(
        _pageIndex + 1,
        duration: const Duration(milliseconds: 720),
        curve: Curves.easeOutExpo,
      );
    });
  }

  bool _isCurrentItem(ChannelHeroItem item) {
    if (_items.isEmpty) return false;
    return _items[_current.clamp(0, _items.length - 1)].id == item.id;
  }

  void _handlePreviewStarted(ChannelHeroItem item) {
    if (!_isCurrentItem(item)) return;
    _autoSlideTimer?.cancel();
  }

  void _handlePreviewFinished(ChannelHeroItem item) {
    if (!_isCurrentItem(item)) return;
    _scheduleNextSlide(widget.postPreviewDwell);
  }

  void _handlePreviewUnavailable(ChannelHeroItem item) {
    if (!_isCurrentItem(item)) return;
    _scheduleNextSlide(widget.autoPlayInterval);
  }

  void _goToRelativePage(int delta) {
    if (!_pageController.hasClients || _items.length <= 1) return;
    _pageController.animateToPage(
      _pageIndex + delta,
      duration: const Duration(milliseconds: 720),
      curve: Curves.easeOutExpo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items.isEmpty) return const SizedBox.shrink();
    final current = _current.clamp(0, items.length - 1);

    return AspectRatio(
      key: const ValueKey('channel-hero-carousel'),
      aspectRatio: ChannelLayoutTokens.heroAspectRatio,
      child: Stack(
        children: [
          Positioned.fill(
            bottom: 48,
            child: PageView.builder(
              key: const ValueKey('channel-hero-page-view'),
              controller: _pageController,
              clipBehavior: Clip.none,
              itemCount: items.length == 1 ? 1 : null,
              onPageChanged: (page) {
                final index = page % items.length;
                setState(() {
                  _pageIndex = page;
                  _current = index;
                });
                _restartAutoSlide();
              },
              itemBuilder: (context, page) {
                final index = page % items.length;
                return AnimatedBuilder(
                  animation: _pageController,
                  builder: (context, _) {
                    final visiblePage = _pageController.hasClients
                        ? _pageController.page ?? _pageIndex.toDouble()
                        : _pageIndex.toDouble();
                    final distance = (page - visiblePage)
                        .clamp(-1.5, 1.5)
                        .toDouble();
                    final emphasis = distance.abs().clamp(0.0, 1.0);
                    final scale = 1 - (0.14 * emphasis);
                    final opacity = 1 - (0.68 * emphasis);

                    return Transform.scale(
                      scale: scale,
                      child: Opacity(
                        opacity: opacity,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: _ChannelHeroCard(
                            item: items[index],
                            imageBuilder: widget.imageBuilder,
                            onItemTap: widget.onItemTap,
                            onPrimaryAction: widget.onPrimaryAction,
                            enablePrimaryAction: widget.enablePrimaryAction,
                            active: index == current,
                            parallax: distance,
                            previewDelay: widget.previewDelay,
                            previewDuration: widget.previewDuration,
                            previewInitializationTimeout:
                                widget.previewInitializationTimeout,
                            previewBuilder: widget.previewBuilder,
                            onPreviewStarted: () =>
                                _handlePreviewStarted(items[index]),
                            onPreviewFinished: () =>
                                _handlePreviewFinished(items[index]),
                            onPreviewUnavailable: () =>
                                _handlePreviewUnavailable(items[index]),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Positioned(
            left: 22,
            right: 22,
            bottom: 2,
            child: _ChannelHeroHud(
              current: current,
              total: items.length,
              onPrevious: items.length > 1 ? () => _goToRelativePage(-1) : null,
              onNext: items.length > 1 ? () => _goToRelativePage(1) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelHeroHud extends StatelessWidget {
  const _ChannelHeroHud({
    required this.current,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int current;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final safeTotal = total < 1 ? 1 : total;
    final progress = (current + 1) / safeTotal;
    const counterStyle = TextStyle(
      color: Colors.white70,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
    );

    return Row(
      key: const ValueKey('channel-hero-hud'),
      children: [
        Text(
          (current + 1).toString().padLeft(2, '0'),
          key: const ValueKey('channel-hero-current'),
          style: counterStyle.copyWith(color: Colors.white),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 62,
          height: 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AnimatedContainer(
                  key: const ValueKey('channel-hero-progress-fill'),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  width: 62 * progress,
                  decoration: BoxDecoration(
                    color: AppChromeColors.watchedProgress,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          safeTotal.toString().padLeft(2, '0'),
          key: const ValueKey('channel-hero-total'),
          style: counterStyle,
        ),
        const Spacer(),
        _HeroNavigationButton(
          key: const ValueKey('channel-hero-prev'),
          tooltip: 'Destaque anterior',
          icon: Icons.arrow_back_rounded,
          onPressed: onPrevious,
        ),
        const SizedBox(width: 8),
        _HeroNavigationButton(
          key: const ValueKey('channel-hero-next'),
          tooltip: 'Próximo destaque',
          icon: Icons.arrow_forward_rounded,
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _HeroNavigationButton extends StatelessWidget {
  const _HeroNavigationButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 38,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        iconSize: 18,
        color: Colors.white,
        disabledColor: Colors.white24,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.28),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class ChannelHeroSkeleton extends StatelessWidget {
  const ChannelHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      key: const ValueKey('channel-hero-skeleton'),
      aspectRatio: ChannelLayoutTokens.heroAspectRatio,
      child: const SkeletonBox(
        width: double.infinity,
        height: double.infinity,
        borderRadius: 0,
        dark: true,
      ),
    );
  }
}

class ChannelHeroUnavailable extends StatelessWidget {
  const ChannelHeroUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AspectRatio(
      key: const ValueKey('channel-required-hero-placeholder'),
      aspectRatio: ChannelLayoutTokens.heroAspectRatio,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.image_not_supported_outlined,
                color: theme.colorScheme.onSurfaceVariant,
                size: 30,
              ),
              const SizedBox(height: 10),
              Text(
                'Destaque temporariamente indisponível',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChannelHeroCard extends StatelessWidget {
  const _ChannelHeroCard({
    required this.item,
    required this.imageBuilder,
    required this.onItemTap,
    required this.onPrimaryAction,
    required this.enablePrimaryAction,
    required this.active,
    required this.parallax,
    required this.previewDelay,
    required this.previewDuration,
    required this.previewInitializationTimeout,
    required this.previewBuilder,
    required this.onPreviewStarted,
    required this.onPreviewFinished,
    required this.onPreviewUnavailable,
  });

  final ChannelHeroItem item;
  final ChannelHeroImageBuilder imageBuilder;
  final ValueChanged<ChannelHeroItem>? onItemTap;
  final ValueChanged<ChannelHeroItem>? onPrimaryAction;
  final bool enablePrimaryAction;
  final bool active;
  final double parallax;
  final Duration previewDelay;
  final Duration previewDuration;
  final Duration previewInitializationTimeout;
  final ChannelHeroPreviewBuilder? previewBuilder;
  final VoidCallback onPreviewStarted;
  final VoidCallback onPreviewFinished;
  final VoidCallback onPreviewUnavailable;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ChannelLayoutTokens.heroCardRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ChannelLayoutTokens.heroCardRadius),
        child: _ChannelHeroContent(
          item: item,
          imageBuilder: imageBuilder,
          onItemTap: onItemTap,
          onPrimaryAction: onPrimaryAction,
          enablePrimaryAction: enablePrimaryAction,
          active: active,
          parallax: parallax,
          previewDelay: previewDelay,
          previewDuration: previewDuration,
          previewInitializationTimeout: previewInitializationTimeout,
          previewBuilder: previewBuilder,
          onPreviewStarted: onPreviewStarted,
          onPreviewFinished: onPreviewFinished,
          onPreviewUnavailable: onPreviewUnavailable,
        ),
      ),
    );
  }
}

class _ChannelHeroContent extends StatefulWidget {
  const _ChannelHeroContent({
    required this.item,
    required this.imageBuilder,
    required this.onItemTap,
    required this.onPrimaryAction,
    required this.enablePrimaryAction,
    required this.active,
    required this.parallax,
    required this.previewDelay,
    required this.previewDuration,
    required this.previewInitializationTimeout,
    required this.previewBuilder,
    required this.onPreviewStarted,
    required this.onPreviewFinished,
    required this.onPreviewUnavailable,
  });

  final ChannelHeroItem item;
  final ChannelHeroImageBuilder imageBuilder;
  final ValueChanged<ChannelHeroItem>? onItemTap;
  final ValueChanged<ChannelHeroItem>? onPrimaryAction;
  final bool enablePrimaryAction;
  final bool active;
  final double parallax;
  final Duration previewDelay;
  final Duration previewDuration;
  final Duration previewInitializationTimeout;
  final ChannelHeroPreviewBuilder? previewBuilder;
  final VoidCallback onPreviewStarted;
  final VoidCallback onPreviewFinished;
  final VoidCallback onPreviewUnavailable;

  @override
  State<_ChannelHeroContent> createState() => _ChannelHeroContentState();
}

class _ChannelHeroContentState extends State<_ChannelHeroContent>
    with SingleTickerProviderStateMixin {
  static const _fadeDuration = Duration(milliseconds: 220);

  Timer? _delayTimer;
  Timer? _durationTimer;
  Timer? _cleanupTimer;
  bool _previewMounted = false;
  bool _previewVisible = false;
  int _previewGeneration = 0;
  late final AnimationController _contentController;

  bool get _canPreview {
    final url = widget.item.previewUrl?.trim();
    return widget.active && url != null && url.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      value: widget.active ? 0 : 1,
    );
    if (widget.active) _contentController.forward();
    _schedulePreview();
  }

  @override
  void didUpdateWidget(covariant _ChannelHeroContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _contentController.forward(from: 0);
    } else if (oldWidget.active && !widget.active) {
      _contentController.value = 0;
    }
    if (oldWidget.active != widget.active ||
        oldWidget.item.id != widget.item.id ||
        oldWidget.item.previewUrl != widget.item.previewUrl ||
        oldWidget.previewDelay != widget.previewDelay ||
        oldWidget.previewDuration != widget.previewDuration) {
      _resetPreview();
      _schedulePreview();
    }
  }

  void _schedulePreview() {
    if (!_canPreview) return;
    _delayTimer = Timer(widget.previewDelay, () {
      if (!mounted || !_canPreview) return;
      setState(() => _previewMounted = true);
    });
  }

  void _handlePreviewReady() {
    if (!mounted || !_previewMounted || !_canPreview || _previewVisible) {
      return;
    }
    setState(() => _previewVisible = true);
    widget.onPreviewStarted();
    _durationTimer = Timer(widget.previewDuration, _finishPreview);
  }

  void _handlePreviewUnavailable() {
    if (!mounted || !_previewMounted) return;
    _durationTimer?.cancel();
    setState(() {
      _previewMounted = false;
      _previewVisible = false;
    });
    widget.onPreviewUnavailable();
  }

  void _playPreviewNow() {
    if (!_canPreview) return;
    _delayTimer?.cancel();
    _durationTimer?.cancel();
    _cleanupTimer?.cancel();
    setState(() {
      _previewMounted = true;
      _previewVisible = false;
      _previewGeneration++;
    });
  }

  void _showDefaultItemDetails() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ChannelHeroDetailsSheet(item: widget.item),
    );
  }

  void _handleMoreInfo() {
    final action = widget.onItemTap;
    if (action != null) {
      action(widget.item);
      return;
    }
    _showDefaultItemDetails();
  }

  void _finishPreview() {
    if (!mounted || !_previewMounted) return;
    setState(() => _previewVisible = false);
    widget.onPreviewFinished();
    _cleanupTimer = Timer(_fadeDuration, () {
      if (!mounted) return;
      setState(() => _previewMounted = false);
    });
  }

  void _resetPreview() {
    _delayTimer?.cancel();
    _durationTimer?.cancel();
    _cleanupTimer?.cancel();
    _delayTimer = null;
    _durationTimer = null;
    _cleanupTimer = null;
    _previewMounted = false;
    _previewVisible = false;
  }

  @override
  void dispose() {
    _resetPreview();
    _contentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance =
        theme.extension<ChannelAppearance>() ?? ChannelAppearance.tvSimBrasil;
    final showAction =
        widget.enablePrimaryAction &&
        (widget.onPrimaryAction != null || _canPreview);
    final primaryActionLabel =
        widget.item.primaryActionLabel?.trim().isNotEmpty == true
        ? widget.item.primaryActionLabel!.trim()
        : 'Assistir';
    // Todo destaque acionável usa o mesmo par de CTAs. Quando o conteúdo não
    // possui uma rota própria (como os catálogos locais dos parceiros), o CTA
    // secundário abre os dados disponíveis no próprio item.
    final showMoreInfo = widget.onItemTap != null || showAction;

    Widget? preview;
    if (_previewMounted) {
      preview = widget.previewBuilder?.call(
        context,
        widget.item,
        _handlePreviewReady,
        _handlePreviewUnavailable,
      );
      preview ??= _HeroVideoPreview(
        key: ValueKey('${widget.item.previewUrl}-$_previewGeneration'),
        source: widget.item.previewUrl!,
        initializationTimeout: widget.previewInitializationTimeout,
        onReady: _handlePreviewReady,
        onUnavailable: _handlePreviewUnavailable,
      );
    }

    return Semantics(
      button: widget.onItemTap != null,
      label: widget.item.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onItemTap == null
            ? null
            : () => widget.onItemTap!(widget.item),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Transform.scale(
              scale: 1.14,
              child: Transform.translate(
                offset: Offset(widget.parallax * -16, 0),
                child: widget.imageBuilder(context, widget.item),
              ),
            ),
            if (preview != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: 1.14,
                    child: AnimatedOpacity(
                      key: const ValueKey('channel-hero-video-preview'),
                      opacity: _previewVisible ? 1 : 0,
                      duration: _fadeDuration,
                      child: preview,
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.98),
                      Colors.black.withValues(alpha: 0.52),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.52, 0.82],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.black.withValues(alpha: 0.42),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.68],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.item.badgeLabel != null)
                    _HeroPreviewVisibility(
                      key: const ValueKey('channel-hero-preview-badge'),
                      visible: !_previewVisible,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _HeroReveal(
                            controller: _contentController,
                            start: 0,
                            child: _ChannelHeroBadge(
                              label: widget.item.badgeLabel!,
                              color: appearance.primary,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  if (!widget.item.titleEmbeddedInImage)
                    KeyedSubtree(
                      key: const ValueKey('channel-hero-persistent-title'),
                      child: _HeroReveal(
                        controller: _contentController,
                        start: 0.07,
                        child: _ChannelHeroTitle(item: widget.item),
                      ),
                    ),
                  _HeroPreviewVisibility(
                    key: const ValueKey('channel-hero-preview-details'),
                    visible: !_previewVisible,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!widget.item.titleEmbeddedInImage)
                          const SizedBox(height: 10),
                        _HeroReveal(
                          controller: _contentController,
                          start: 0.14,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (widget.item.matchPercentage != null)
                                Text(
                                  '${widget.item.matchPercentage!.clamp(0, 100)}% compatível',
                                  key: const ValueKey('channel-hero-match'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: appearance.primary,
                                    fontSize: ChannelLayoutTokens
                                        .heroMetadataTextSize,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              Text(
                                widget.item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: Colors.white70,
                                  fontSize:
                                      ChannelLayoutTokens.heroMetadataTextSize,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (widget.item.rating != null)
                                _ChannelAgeRatingBadge(
                                  rating: widget.item.rating!,
                                  compact: true,
                                ),
                              if (widget.item.qualityLabel.trim().isNotEmpty)
                                _HeroQualityBadge(
                                  label: widget.item.qualityLabel,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        _HeroReveal(
                          controller: _contentController,
                          start: 0.21,
                          child: Text(
                            widget.item.resolvedSynopsis,
                            key: const ValueKey('channel-hero-synopsis'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.74),
                              fontSize: 12.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (showAction || showMoreInfo) ...[
                          const SizedBox(height: 16),
                          _HeroReveal(
                            controller: _contentController,
                            start: 0.28,
                            child: Row(
                              children: [
                                if (showAction)
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const ValueKey(
                                        'channel-hero-primary-action',
                                      ),
                                      onPressed: () {
                                        final action = widget.onPrimaryAction;
                                        if (action != null) {
                                          action(widget.item);
                                        } else {
                                          _playPreviewNow();
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        foregroundColor: Colors.black,
                                        backgroundColor: Colors.white,
                                        minimumSize: const Size(0, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        textStyle:
                                            const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ).copyWith(
                                              fontFamily: ChannelLayoutTokens
                                                  .appFontFamily,
                                            ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 19,
                                      ),
                                      label: Text(
                                        primaryActionLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                if (showAction && showMoreInfo)
                                  const SizedBox(width: 8),
                                if (showMoreInfo)
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: const ValueKey(
                                        'channel-hero-secondary-action',
                                      ),
                                      onPressed: _handleMoreInfo,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor: Colors.black
                                            .withValues(alpha: 0.34),
                                        minimumSize: const Size(0, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        side: BorderSide(
                                          color: Colors.white.withValues(
                                            alpha: 0.24,
                                          ),
                                        ),
                                        textStyle:
                                            const TextStyle(
                                              fontSize: 10.75,
                                              fontWeight: FontWeight.w700,
                                            ).copyWith(
                                              fontFamily: ChannelLayoutTokens
                                                  .appFontFamily,
                                            ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.info_outline_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Mais informações',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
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

class _ChannelHeroDetailsSheet extends StatelessWidget {
  const _ChannelHeroDetailsSheet({required this.item});

  final ChannelHeroItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance =
        theme.extension<ChannelAppearance>() ?? ChannelAppearance.tvSimBrasil;

    return Material(
      key: const ValueKey('channel-hero-default-details'),
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              item.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w800,
                fontFamily: ChannelLayoutTokens.appFontFamily,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (item.matchPercentage != null)
                  Text(
                    '${item.matchPercentage!.clamp(0, 100)}% compatível',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: appearance.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                Text(
                  item.subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (item.rating != null)
                  _ChannelAgeRatingBadge(rating: item.rating!, compact: true),
                if (item.qualityLabel.trim().isNotEmpty)
                  _HeroQualityBadge(label: item.qualityLabel),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              item.resolvedSynopsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  foregroundColor: Colors.black,
                  backgroundColor: Colors.white,
                ),
                child: const Text('Fechar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroReveal extends StatelessWidget {
  const _HeroReveal({
    required this.controller,
    required this.start,
    required this.child,
  });

  final AnimationController controller;
  final double start;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final end = (start + 0.58).clamp(0.0, 1.0).toDouble();
    final animation = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutExpo),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.18),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }
}

class _HeroPreviewVisibility extends StatelessWidget {
  const _HeroPreviewVisibility({
    super.key,
    required this.visible,
    required this.child,
  });

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: ClipRect(
          child: AnimatedAlign(
            alignment: Alignment.topCenter,
            heightFactor: visible ? 1 : 0,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: Duration(milliseconds: visible ? 180 : 120),
              curve: Curves.easeOut,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChannelHeroBadge extends StatelessWidget {
  const _ChannelHeroBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.7),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: const SizedBox.square(dimension: 7),
            ),
            const SizedBox(width: 7),
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: ChannelLayoutTokens.heroBadgeTextSize,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroQualityBadge extends StatelessWidget {
  const _HeroQualityBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Text(
          label,
          key: const ValueKey('channel-hero-quality'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class _HeroVideoPreview extends StatefulWidget {
  const _HeroVideoPreview({
    super.key,
    required this.source,
    required this.initializationTimeout,
    required this.onReady,
    required this.onUnavailable,
  });

  final String source;
  final Duration initializationTimeout;
  final VoidCallback onReady;
  final VoidCallback onUnavailable;

  @override
  State<_HeroVideoPreview> createState() => _HeroVideoPreviewState();
}

class _HeroVideoPreviewState extends State<_HeroVideoPreview> {
  VideoPlayerController? _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final source = widget.source.trim();
    final controller = source.startsWith('asset:')
        ? VideoPlayerController.asset(
            source.substring('asset:'.length),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(source),
            httpHeaders: ApiConfig.videoRequestHeaders,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
    _controller = controller;

    try {
      await controller.initialize().timeout(widget.initializationTimeout);
      if (!mounted || !identical(_controller, controller)) {
        await controller.dispose();
        return;
      }
      await controller.setVolume(0);
      await controller.setLooping(false);
      await controller.seekTo(Duration.zero);
      await controller.play();
      if (!mounted || !identical(_controller, controller)) return;
      setState(() => _initialized = true);
      widget.onReady();
    } catch (_) {
      if (identical(_controller, controller)) _controller = null;
      await controller.dispose();
      if (mounted) widget.onUnavailable();
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_initialized || controller == null) {
      return const SizedBox.expand();
    }
    final size = controller.value.size;
    if (size.width <= 0 || size.height <= 0) {
      return const SizedBox.expand();
    }
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}

class _ChannelHeroTitle extends StatelessWidget {
  const _ChannelHeroTitle({required this.item});

  final ChannelHeroItem item;

  @override
  Widget build(BuildContext context) {
    final source = item.titleArtworkSource;
    if (source != null) {
      return SizedBox(
        key: const ValueKey('channel-hero-title-artwork'),
        width: 300,
        height: 96,
        child: _HeroTitleArtwork(source: source, fallbackTitle: item.title),
      );
    }

    return _FallbackHeroTitle(title: item.title);
  }
}

class _HeroTitleArtwork extends StatelessWidget {
  const _HeroTitleArtwork({required this.source, required this.fallbackTitle});

  final String source;
  final String fallbackTitle;

  @override
  Widget build(BuildContext context) {
    return TitleArtworkImage(
      source: source,
      fallback: _FallbackHeroTitle(title: fallbackTitle),
      alignment: Alignment.bottomLeft,
    );
  }
}

class _FallbackHeroTitle extends StatelessWidget {
  const _FallbackHeroTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final length = title.characters.length;
    final fontSize = length <= 18
        ? ChannelLayoutTokens.heroTitleShortSize
        : length <= 30
        ? ChannelLayoutTokens.heroTitleMediumSize
        : ChannelLayoutTokens.heroTitleLongSize;
    return Text(
      title.toUpperCase(),
      key: const ValueKey('channel-hero-text-title'),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: Colors.white,
        fontFamily: ChannelLayoutTokens.appFontFamily,
        fontSize: fontSize,
        height: 0.98,
        letterSpacing: -0.7,
        fontWeight: FontWeight.w900,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 10)],
      ),
    );
  }
}

class _ChannelAgeRatingBadge extends StatelessWidget {
  const _ChannelAgeRatingBadge({required this.rating, this.compact = false});

  final String rating;
  final bool compact;

  @override
  Widget build(BuildContext context) => ContentRatingBadge(
    key: const ValueKey('channel-hero-rating'),
    rating: rating,
    size: compact ? 20 : 32,
  );
}
