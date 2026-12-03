import 'package:flutter/material.dart';

import '../../../../app/theme/app_chrome_colors.dart';
import '../../../../app/theme/channel_appearance.dart';

// ─── Nav item ─────────────────────────────────────────────────────────────

class _NavItem {
  const _NavItem({
    required this.label,
    required this.outlineIcon,
    required this.filledIcon,
  });

  final String label;
  final IconData outlineIcon;
  final IconData filledIcon;
}

// Quatro itens canônicos. Páginas auxiliares, como Linha e Comunidade, são
// administradas pelo ChannelShell e mantêm Explorar selecionado; portanto não
// ganham ícones próprios nesta barra.
const _navItems = <_NavItem>[
  _NavItem(
    label: 'Início',
    outlineIcon: Icons.home_outlined,
    filledIcon: Icons.home_rounded,
  ),
  _NavItem(
    label: 'Ao vivo',
    outlineIcon: Icons.sensors_outlined,
    filledIcon: Icons.sensors_rounded,
  ),
  _NavItem(
    label: 'Explorar',
    outlineIcon: Icons.public_outlined,
    filledIcon: Icons.public_rounded,
  ),
  _NavItem(
    label: 'Perfil',
    outlineIcon: Icons.person_outline_rounded,
    filledIcon: Icons.person_rounded,
  ),
];

// Duração/curva compartilhada por todos os elementos que reagem à troca de
// aba (indicador, ícone, label) — mesmo timing em tudo pra blend ficar
// coeso em vez de cada parte animar num ritmo diferente.
const _navTransitionDuration = Duration(milliseconds: 320);
const _navTransitionCurve = Curves.easeOutCubic;

// ─── Bottom bar ────────────────────────────────────────────────────────────

/// Bottom bar flutuante e minimalista — pílula oval flat (sem liquid glass:
/// sem blur, refração ou física de jelly), com fundo escuro fixo e um
/// destaque sutil que desliza atrás do item ativo.
///
/// A geometria é fixa para todos os canais. Quando cores específicas não são
/// informadas, ícone/título (ativos ou não) e a pílula seguem
/// [AppChromeColors] — não variam por tenant.
class MotionBottomBar extends StatelessWidget {
  const MotionBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.activeColor,
    this.inactiveColor,
    this.pillColor,
    this.indicatorColor,
    this.itemKeyPrefix,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? pillColor;
  final Color? indicatorColor;
  final String? itemKeyPrefix;

  /// Fixa no tema escuro canônico em todos os canais — a identidade do tenant
  /// fica restrita ao destaque sutil atrás do item ativo (ver
  /// [indicatorColor]).
  static Color basePillColor(BuildContext context) =>
      AppChromeColors.background(context);

  // A pílula é deliberadamente mais curta que a largura da tela e mantém
  // altura suficiente para uma área de toque confortável em cada item.
  static const double _barHeight = 48;
  static const double _horizontalMargin = 44;
  static const double _topMargin = 8;
  static const double _bottomMargin = 6;

  /// Distância entre o topo da pílula e o topo do espaço reservado pra ela
  /// (a margem de cima, [_topMargin]).
  ///
  /// Importante: com `Scaffold.extendBody: true` (ver MainShellPage), o
  /// Flutter já soma a altura TOTAL renderizada do `bottomNavigationBar`
  /// (pílula + as margens de cima/baixo, ou seja, a área inteira desta
  /// widget) ao `MediaQuery.paddingOf(context).bottom` que o `body` enxerga
  /// (`_BodyBuilder` em scaffold.dart faz
  /// `max(paddingBottom, bottomWidgetsHeight)`). Ou seja: telas como o
  /// ExploreTab, ao lerem `MediaQuery.paddingOf(context).bottom`, já caem no
  /// topo do espaço reservado — não no topo da pílula em si, que fica
  /// [pillTopInset] px mais abaixo. Basta SUBTRAIR esse valor do bottom
  /// inset lido no body pra achar o topo real da pílula; somar um offset
  /// (em vez de subtrair) conta a altura da barra duas vezes e cria um vão
  /// vazio enorme acima dela.
  static const double pillTopInset = _topMargin;

  /// Ícone e título — ativos ou não — seguem o contraste fixo contra a
  /// pílula (ver [basePillColor]). Não pode depender
  /// do `textSecondary`/`primary` de cada tema, que variam por tenant e
  /// podem não ter contraste suficiente.
  static Color baseInactiveColor(BuildContext context) =>
      AppChromeColors.foreground(context);
  static Color baseActiveColor(BuildContext context) =>
      AppChromeColors.foreground(context);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = theme.extension<ChannelAppearance>();
    final resolvedActiveColor = activeColor ?? baseActiveColor(context);
    final resolvedInactiveColor = inactiveColor ?? baseInactiveColor(context);
    final resolvedPillColor = pillColor ?? basePillColor(context);
    final resolvedIndicatorColor =
        indicatorColor ??
        (appearance?.indicator ?? resolvedActiveColor).withValues(alpha: 0.16);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          _horizontalMargin,
          _topMargin,
          _horizontalMargin,
          _bottomMargin,
        ),
        child: SizedBox(
          height: _barHeight,
          child: DecoratedBox(
            key: const ValueKey('motion-bottom-bar-pill'),
            decoration: BoxDecoration(
              color: resolvedPillColor,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / _navItems.length;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: _navTransitionDuration,
                      curve: _navTransitionCurve,
                      left: itemWidth * selectedIndex,
                      top: 7,
                      bottom: 7,
                      width: itemWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: DecoratedBox(
                          key: const ValueKey('motion-bottom-bar-indicator'),
                          decoration: BoxDecoration(
                            color: resolvedIndicatorColor,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < _navItems.length; i++)
                          Expanded(
                            child: _NavItemButton(
                              key: itemKeyPrefix == null
                                  ? null
                                  : ValueKey('$itemKeyPrefix-$i'),
                              item: _navItems[i],
                              selected: i == selectedIndex,
                              activeColor: resolvedActiveColor,
                              inactiveColor: resolvedInactiveColor,
                              onTap: () => onSelected(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItemButton extends StatelessWidget {
  const _NavItemButton({
    super.key,
    required this.item,
    required this.selected,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? activeColor : inactiveColor;
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: AnimatedDefaultTextStyle(
          duration: _navTransitionDuration,
          curve: _navTransitionCurve,
          style:
              labelStyle?.copyWith(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ) ??
              TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: _navTransitionDuration,
                switchInCurve: _navTransitionCurve,
                switchOutCurve: _navTransitionCurve,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Icon(
                  selected ? item.filledIcon : item.outlineIcon,
                  key: ValueKey(selected),
                  color: color,
                  size: ChannelLayoutTokens.actionIconSize,
                ),
              ),
              const SizedBox(height: 1),
              Text(item.label),
            ],
          ),
        ),
      ),
    );
  }
}
