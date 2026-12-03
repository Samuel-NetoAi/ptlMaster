import 'package:flutter/material.dart';

import '../theme/app_chrome_colors.dart';
import '../theme/channel_appearance.dart';
import 'skeleton.dart';

/// Faixa canônica de categorias baseada na Home da TV Sim Brasil.
///
/// Todos os canais compartilham medidas, tipografia e interação — chrome de
/// navegação, então texto e indicador seguem [AppChromeColors] (tema escuro
/// canônico), nunca a cor do canal.
class ChannelCategoryTabs extends StatefulWidget {
  const ChannelCategoryTabs({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.transparentBackground = false,
    this.topPadding = ChannelLayoutTokens.categoryTopPadding,
  }) : loading = false;

  const ChannelCategoryTabs.loading({
    super.key,
    this.transparentBackground = false,
    this.topPadding = ChannelLayoutTokens.categoryTopPadding,
  }) : items = const [],
       selectedIndex = 0,
       onSelected = null,
       loading = true;

  final List<String> items;
  final int selectedIndex;
  final ValueChanged<int>? onSelected;
  final bool loading;
  final bool transparentBackground;
  final double topPadding;

  @override
  State<ChannelCategoryTabs> createState() => _ChannelCategoryTabsState();
}

class _ChannelCategoryTabsState extends State<ChannelCategoryTabs> {
  final _rowKey = GlobalKey();
  final _scrollController = ScrollController();
  List<GlobalKey> _tabKeys = const [];
  Rect? _indicatorRect;

  @override
  void initState() {
    super.initState();
    _tabKeys = List.generate(widget.items.length, (_) => GlobalKey());
    _scheduleMeasure(revealSelected: true);
  }

  @override
  void didUpdateWidget(covariant ChannelCategoryTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _tabKeys = List.generate(widget.items.length, (_) => GlobalKey());
    }
    _scheduleMeasure(
      revealSelected:
          oldWidget.selectedIndex != widget.selectedIndex ||
          oldWidget.items != widget.items,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleMeasure({bool revealSelected = false, int? revealIndex}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measure();
      if (revealSelected || revealIndex != null) {
        _revealTab(revealIndex ?? widget.selectedIndex);
      }
    });
  }

  /// Mede a posição/tamanho reais do rótulo selecionado (relativa à [Row]
  /// que os contém, não à tela) pra desenhar um único indicador que desliza
  /// até lá — em vez de cada aba animar seu próprio traço independente.
  void _measure() {
    if (!mounted || widget.items.isEmpty || _tabKeys.isEmpty) return;
    final index = widget.selectedIndex.clamp(0, widget.items.length - 1);
    if (index >= _tabKeys.length) return;
    final tabBox =
        _tabKeys[index].currentContext?.findRenderObject() as RenderBox?;
    final rowBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (tabBox == null ||
        rowBox == null ||
        !tabBox.attached ||
        !rowBox.attached) {
      return;
    }
    final offset = tabBox.localToGlobal(Offset.zero, ancestor: rowBox);
    final rect = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      tabBox.size.width,
      tabBox.size.height,
    );
    if (rect != _indicatorRect) {
      setState(() => _indicatorRect = rect);
    }
  }

  /// Move a aba escolhida para o começo visível da faixa. A seleção é
  /// controlada pelo pai, mas o deslocamento pertence a este componente e
  /// funciona para qualquer quantidade, nome ou largura de categoria.
  void _revealTab(int requestedIndex) {
    if (!mounted ||
        widget.items.isEmpty ||
        !_scrollController.hasClients ||
        _tabKeys.isEmpty) {
      return;
    }
    final index = requestedIndex.clamp(0, widget.items.length - 1);
    if (index >= _tabKeys.length) return;
    final tabBox =
        _tabKeys[index].currentContext?.findRenderObject() as RenderBox?;
    final rowBox = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    if (tabBox == null ||
        rowBox == null ||
        !tabBox.attached ||
        !rowBox.attached) {
      return;
    }

    final tabOffset = tabBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
    final target = tabOffset.clamp(
      _scrollController.position.minScrollExtent,
      _scrollController.position.maxScrollExtent,
    );
    if ((_scrollController.offset - target).abs() < 0.5) return;
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.loading && widget.items.isEmpty) return const SizedBox.shrink();

    return ColoredBox(
      key: const ValueKey('channel-category-tabs'),
      color: widget.transparentBackground ? Colors.transparent : Colors.black,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          ChannelLayoutTokens.contentHorizontalPadding,
          widget.topPadding,
          ChannelLayoutTokens.contentHorizontalPadding,
          ChannelLayoutTokens.categoryBottomPadding,
        ),
        child: SizedBox(
          height: ChannelLayoutTokens.categoryBarHeight,
          child: widget.loading ? _buildLoading() : _buildTabs(context),
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 4,
      separatorBuilder: (_, _) =>
          const SizedBox(width: ChannelLayoutTokens.categoryTabSpacing),
      itemBuilder: (_, _) => const SkeletonBox(
        width: 58,
        height: 15,
        borderRadius: 999,
        dark: true,
      ),
    );
  }

  Widget _buildTabs(BuildContext context) {
    final theme = Theme.of(context);
    final safeSelectedIndex = widget.selectedIndex.clamp(
      0,
      widget.items.length - 1,
    );
    final indicatorColor = AppChromeColors.foreground(context);

    final selectedTextStyle = theme.textTheme.bodyLarge?.copyWith(
      fontSize: ChannelLayoutTokens.categoryTextSize,
      letterSpacing: 0.1,
      fontWeight: FontWeight.w600,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final selectedPainter = TextPainter(
          text: TextSpan(
            text: widget.items[safeSelectedIndex],
            style: selectedTextStyle,
          ),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final trailingSpace = (constraints.maxWidth - selectedPainter.width)
            .clamp(0.0, constraints.maxWidth);

        return SingleChildScrollView(
          key: const ValueKey('channel-category-tabs-scroll'),
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          physics: const ClampingScrollPhysics(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Row(
                key: _rowKey,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < widget.items.length; index++) ...[
                    if (index > 0)
                      const SizedBox(
                        width: ChannelLayoutTokens.categoryTabSpacing,
                      ),
                    GestureDetector(
                      key: ValueKey('channel-category-tab-$index'),
                      onTap: () {
                        widget.onSelected?.call(index);
                        _scheduleMeasure(revealIndex: index);
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        key: _tabKeys[index],
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          widget.items[index],
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: ChannelLayoutTokens.categoryTextSize,
                            letterSpacing: 0.1,
                            color: safeSelectedIndex == index
                                ? indicatorColor
                                : indicatorColor.withValues(alpha: 0.55),
                            fontWeight: safeSelectedIndex == index
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ],
                  SizedBox(width: trailingSpace),
                ],
              ),
              if (_indicatorRect != null)
                AnimatedPositioned(
                  key: const ValueKey('channel-category-indicator'),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  left: _indicatorRect!.left,
                  // Colado logo abaixo do texto (só o respiro de baixo do
                  // Container acima), não mais no fim da faixa inteira.
                  top:
                      _indicatorRect!.height -
                      ChannelLayoutTokens.categoryIndicatorHeight,
                  width: _indicatorRect!.width,
                  height: ChannelLayoutTokens.categoryIndicatorHeight,
                  child: DecoratedBox(
                    key: const ValueKey('channel-category-indicator-fill'),
                    decoration: BoxDecoration(
                      color: indicatorColor,
                      borderRadius: BorderRadius.circular(
                        ChannelLayoutTokens.bottomBarRadius,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
