import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/channel_page_contract.dart';
import 'motion_bottom_bar.dart';

typedef ChannelShellPageBuilder =
    Widget Function(
      BuildContext context,
      ChannelShellNavigation navigation,
      bool active,
    );

typedef ChannelShellSystemUiStyleBuilder =
    SystemUiOverlayStyle Function(
      BuildContext context,
      ChannelPage selectedPage,
      String? auxiliaryPageId,
    );

typedef ChannelAuxiliaryPageOpener = void Function(String id, {Object? extra});

@immutable
class ChannelShellNavigation {
  const ChannelShellNavigation._({
    required this.selectedPage,
    required this.auxiliaryPageId,
    required this.auxiliaryPageExtra,
    required this.selectPage,
    required this.openAuxiliaryPage,
  });

  final ChannelPage selectedPage;
  final String? auxiliaryPageId;
  final Object? auxiliaryPageExtra;
  final ValueChanged<ChannelPage> selectPage;
  final ChannelAuxiliaryPageOpener openAuxiliaryPage;
}

class ChannelAuxiliaryPage {
  const ChannelAuxiliaryPage({
    required this.id,
    required this.bottomBarPage,
    required this.builder,
  });

  final String id;
  final ChannelPage bottomBarPage;
  final ChannelShellPageBuilder builder;
}

/// Shell canônico dos canais.
///
/// Centraliza seleção, transição, preservação do estado das páginas e bottom
/// bar. Marca, tema e dados continuam sendo fornecidos externamente.
class ChannelShell extends StatefulWidget {
  const ChannelShell({
    super.key,
    required this.pages,
    this.auxiliaryPages = const [],
    this.background,
    this.bottomBarItemKeyPrefix,
    this.bottomBarPillColor,
    this.systemUiStyleBuilder,
    this.initialPage = ChannelPage.home,
    this.initialAuxiliaryPageId,
    this.initialAuxiliaryPageExtra,
    this.onPageChanged,
  }) : assert(
         pages.length == ChannelPage.values.length,
         'Todas as quatro páginas canônicas devem ser fornecidas.',
       );

  final Map<ChannelPage, ChannelShellPageBuilder> pages;
  final List<ChannelAuxiliaryPage> auxiliaryPages;
  final Widget? background;
  final String? bottomBarItemKeyPrefix;
  final Color? bottomBarPillColor;
  final ChannelShellSystemUiStyleBuilder? systemUiStyleBuilder;
  final ChannelPage initialPage;
  final String? initialAuxiliaryPageId;
  final Object? initialAuxiliaryPageExtra;
  final ValueChanged<ChannelPage>? onPageChanged;

  @override
  State<ChannelShell> createState() => _ChannelShellState();
}

class _ChannelShellState extends State<ChannelShell>
    with SingleTickerProviderStateMixin {
  static const _transitionDuration = Duration(milliseconds: 320);
  static const _transitionCurve = Curves.easeOutCubic;

  late int _selectedSlot;
  Object? _auxiliaryPageExtra;
  late final AnimationController _contentFadeController;
  late final Animation<double> _contentFade;

  int get _canonicalPageCount => ChannelPage.values.length;

  ChannelAuxiliaryPage? get _selectedAuxiliary {
    final auxiliaryIndex = _selectedSlot - _canonicalPageCount;
    if (auxiliaryIndex < 0 || auxiliaryIndex >= widget.auxiliaryPages.length) {
      return null;
    }
    return widget.auxiliaryPages[auxiliaryIndex];
  }

  ChannelPage get _selectedPage =>
      _selectedAuxiliary?.bottomBarPage ?? ChannelPage.values[_selectedSlot];

  @override
  void initState() {
    super.initState();
    _validateConfiguration();
    final initialAuxiliaryIndex = widget.initialAuxiliaryPageId == null
        ? -1
        : widget.auxiliaryPages.indexWhere(
            (page) => page.id == widget.initialAuxiliaryPageId,
          );
    _selectedSlot = initialAuxiliaryIndex < 0
        ? widget.initialPage.index
        : _canonicalPageCount + initialAuxiliaryIndex;
    _auxiliaryPageExtra = initialAuxiliaryIndex < 0
        ? null
        : widget.initialAuxiliaryPageExtra;
    _contentFadeController = AnimationController(
      vsync: this,
      duration: _transitionDuration,
      value: 1,
    );
    _contentFade = CurvedAnimation(
      parent: _contentFadeController,
      curve: _transitionCurve,
    );
  }

  @override
  void didUpdateWidget(covariant ChannelShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _validateConfiguration();
    if (_selectedSlot >= _canonicalPageCount + widget.auxiliaryPages.length) {
      _selectedSlot = ChannelPage.home.index;
      _auxiliaryPageExtra = null;
    }
  }

  void _validateConfiguration() {
    assert(
      ChannelPage.values.every(widget.pages.containsKey),
      'O ChannelShell exige um builder para cada página canônica.',
    );
    assert(
      widget.auxiliaryPages.map((page) => page.id).toSet().length ==
          widget.auxiliaryPages.length,
      'IDs de páginas auxiliares não podem se repetir.',
    );
    assert(
      widget.initialAuxiliaryPageId == null ||
          widget.auxiliaryPages.any(
            (page) => page.id == widget.initialAuxiliaryPageId,
          ),
      'A página auxiliar inicial precisa estar registrada.',
    );
  }

  @override
  void dispose() {
    _contentFadeController.dispose();
    super.dispose();
  }

  void _selectPage(ChannelPage page) {
    _auxiliaryPageExtra = null;
    _goToSlot(page.index);
  }

  void _openAuxiliaryPage(String id, {Object? extra}) {
    final index = widget.auxiliaryPages.indexWhere((page) => page.id == id);
    assert(index >= 0, 'Página auxiliar desconhecida: $id');
    if (index < 0) return;
    final slot = _canonicalPageCount + index;
    if (slot == _selectedSlot) {
      setState(() => _auxiliaryPageExtra = extra);
      return;
    }
    _auxiliaryPageExtra = extra;
    _goToSlot(slot);
  }

  void _goToSlot(int slot) {
    if (slot == _selectedSlot) return;
    final previousGroup = _transitionGroup(_selectedSlot);
    final nextGroup = _transitionGroup(slot);
    setState(() => _selectedSlot = slot);
    widget.onPageChanged?.call(_selectedPage);
    if (previousGroup != nextGroup) {
      _contentFadeController.forward(from: 0);
    }
  }

  String _transitionGroup(int slot) {
    final auxiliaryIndex = slot - _canonicalPageCount;
    if (auxiliaryIndex >= 0 && auxiliaryIndex < widget.auxiliaryPages.length) {
      return widget.auxiliaryPages[auxiliaryIndex].bottomBarPage.name;
    }
    return ChannelPage.values[slot].name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auxiliary = _selectedAuxiliary;
    final navigation = ChannelShellNavigation._(
      selectedPage: _selectedPage,
      auxiliaryPageId: auxiliary?.id,
      auxiliaryPageExtra: auxiliary == null ? null : _auxiliaryPageExtra,
      selectPage: _selectPage,
      openAuxiliaryPage: _openAuxiliaryPage,
    );
    final pages = <Widget>[
      for (final page in ChannelPage.values)
        KeyedSubtree(
          key: ValueKey(ChannelPageContract.surfaceKey(page)),
          child: widget.pages[page]!(
            context,
            navigation,
            auxiliary == null && _selectedSlot == page.index,
          ),
        ),
      for (var index = 0; index < widget.auxiliaryPages.length; index++)
        KeyedSubtree(
          key: ValueKey('channel-auxiliary-${widget.auxiliaryPages[index].id}'),
          child: widget.auxiliaryPages[index].builder(
            context,
            navigation,
            _selectedSlot == _canonicalPageCount + index,
          ),
        ),
    ];

    Widget shell = Scaffold(
      key: const ValueKey('canonical-channel-shell'),
      extendBody: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ...?widget.background == null ? null : [widget.background!],
          FadeTransition(
            opacity: _contentFade,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.98, end: 1).animate(_contentFade),
              child: IndexedStack(index: _selectedSlot, children: pages),
            ),
          ),
        ],
      ),
      bottomNavigationBar: MotionBottomBar(
        selectedIndex: _selectedPage.index,
        onSelected: (index) => _selectPage(ChannelPage.values[index]),
        itemKeyPrefix: widget.bottomBarItemKeyPrefix,
        pillColor: widget.bottomBarPillColor,
      ),
    );

    if (widget.systemUiStyleBuilder case final styleBuilder?) {
      shell = AnnotatedRegion<SystemUiOverlayStyle>(
        value: styleBuilder(context, _selectedPage, auxiliary?.id),
        child: shell,
      );
    }
    return shell;
  }
}
