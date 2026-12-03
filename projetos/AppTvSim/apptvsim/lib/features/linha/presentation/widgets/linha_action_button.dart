import 'package:flutter/material.dart';

/// Botão de ação com ícone + contagem (curtir/comentar), usado no feed e no
/// visualizador em tela cheia da Linha — que só diferem no tamanho do ícone
/// e do texto (a versão em tela cheia é maior, para ler bem sobre a mídia).
class LinhaActionButton extends StatelessWidget {
  const LinhaActionButton({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.iconSize = 22,
    this.gap = 6,
    this.textColor = Colors.white,
    this.fontSize = 13,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;
  final double iconSize;
  final double gap;
  final Color textColor;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: iconSize, weight: 700),
          SizedBox(width: gap),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
