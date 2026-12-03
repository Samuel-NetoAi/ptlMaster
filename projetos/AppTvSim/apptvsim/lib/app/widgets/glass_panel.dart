import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_chrome_colors.dart';

/// Painel "vidro" — fundo desfocado (mesmo padrão de blur 10σ já usado nos
/// ícones do launcher, `welcome_page.dart`) com preenchimento e borda
/// translúcidos derivados de [AppChromeColors.foreground] (eixo fixo
/// claro/escuro, independente da marca do canal), então funciona nos dois
/// temas sem precisar de ajuste manual.
///
/// Cada instância custa um passe de blur — reservar para poucos painéis
/// "grandes" por tela, não para elementos pequenos como botões.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.borderRadius = 16,
    this.tint,
    this.fillOpacity,
    this.borderOpacity,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;

  /// Cor extra que substitui o eixo preto/branco no preenchimento/borda —
  /// usado quando o painel precisa manter um acento próprio (ex.: verde do
  /// cartão do Admin) sem abrir mão do blur/estilo de vidro.
  final Color? tint;

  /// Permitem reforçar o contraste em usos pontuais sem trocar a cor-base do
  /// painel nem duplicar a implementação do vidro.
  final double? fillOpacity;
  final double? borderOpacity;

  @override
  Widget build(BuildContext context) {
    final base = tint ?? AppChromeColors.foreground(context);
    final fill = base.withValues(
      alpha: fillOpacity ?? (tint == null ? 0.05 : 0.12),
    );
    final border = base.withValues(
      alpha: borderOpacity ?? (tint == null ? 0.14 : 0.32),
    );
    final radius = BorderRadius.circular(borderRadius);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: border),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
