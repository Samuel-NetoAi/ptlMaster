import 'package:flutter/material.dart';
import 'short_page_widgets.dart' show ShortOverlayMetrics;

/// As 3 seções irmãs que compartilham este cabeçalho: Tendência (feed de
/// shorts do Explorar), Comunidade e Linha.
enum ExploreSection { tendencia, comunidade, linha }

/// Cabeçalho compartilhado por Explorar e Linha (Issue: o sublinhado que
/// marca a seção ativa sumia ao trocar de tela, substituído pelo AppTopBar
/// padrão na Linha). As 3 opções — Tendência/Comunidade/Linha — navegam
/// entre si mantendo sempre o mesmo cabeçalho visível, só o sublinhado
/// desliza pra baixo da opção correspondente à tela atual.
class ExploreSectionHeader extends StatelessWidget {
  const ExploreSectionHeader({
    super.key,
    required this.selected,
    required this.onSelectTendencia,
    required this.onSelectComunidade,
    required this.onSelectLinha,
    this.leading,
    this.trailing,
  });

  final ExploreSection selected;
  final VoidCallback onSelectTendencia;
  final VoidCallback onSelectComunidade;
  final VoidCallback onSelectLinha;

  /// Ação contextual à esquerda da primeira seção (ex.: busca do short que
  /// está em evidência no Explorar).
  final Widget? leading;

  /// Ação extra à direita (ex.: o ícone de filtros do Explorar) — omitido
  /// em telas sem equivalente (ex.: Linha).
  final Widget? trailing;

  /// Altura fixa do cabeçalho, igual nas 3 telas que o compartilham. Sem
  /// isso, a altura variava conforme `trailing` estivesse presente (só no
  /// Explorar) — o botão de filtro é mais alto que as labels de texto, o
  /// que fazia o cabeçalho "pular" de tamanho ao trocar de aba.
  static const _height = ShortOverlayMetrics.headerHeight;

  @override
  Widget build(BuildContext context) {
    final tabSpacing = leading == null ? 22.0 : 8.0;
    return SizedBox(
      height: _height,
      child: Row(
        children: [
          if (leading != null) ...[
            SizedBox(height: _height, width: _height, child: leading),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _ExploreTabLabel(
                    label: 'Tendência',
                    selected: selected == ExploreSection.tendencia,
                    onTap: onSelectTendencia,
                  ),
                  SizedBox(width: tabSpacing),
                  _ExploreTabLabel(
                    label: 'Comunidade',
                    selected: selected == ExploreSection.comunidade,
                    onTap: onSelectComunidade,
                  ),
                  SizedBox(width: tabSpacing),
                  _ExploreTabLabel(
                    label: 'Linha do Tempo',
                    selected: selected == ExploreSection.linha,
                    onTap: onSelectLinha,
                  ),
                ],
              ),
            ),
          ),
          if (trailing != null) ...[
            SizedBox(width: leading == null ? 8 : 4),
            SizedBox(height: _height, width: _height, child: trailing),
          ],
        ],
      ),
    );
  }
}

/// Aba de texto com sublinhado no item selecionado — mesmo estilo visual
/// das categorias da Home (`_CategoryTabs`).
class _ExploreTabLabel extends StatelessWidget {
  const _ExploreTabLabel({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.62),
                fontSize: 15.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                shadows: const [
                  Shadow(
                    blurRadius: 8,
                    color: Color(0xAA000000),
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 2.5,
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
