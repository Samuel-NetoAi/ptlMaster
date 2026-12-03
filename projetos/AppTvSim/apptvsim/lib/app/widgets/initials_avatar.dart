import 'package:flutter/material.dart';

/// Extrai até duas iniciais de um nome (ex.: "João Silva" -> "JS").
/// Usado nos avatares que caem no fallback textual por falta de foto.
String nameInitials(String name, {String fallback = 'U'}) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  final initials = parts.take(2).map((part) => part[0].toUpperCase()).join();
  return initials.isEmpty ? fallback : initials;
}

/// Avatar circular com foto de rede (se houver) e fallback de texto ou
/// ícone — usado nas listas/posts/comentários que não passam pelo fluxo
/// completo de `LinhaAvatar`/`UserAvatarBadge`.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.radius,
    this.imageUrl,
    this.text,
    this.icon,
    this.iconSize,
    this.iconColor,
    this.backgroundColor,
    this.textStyle,
  }) : assert(
         text != null || icon != null,
         'informe text ou icon como fallback',
       );

  final double radius;
  final String? imageUrl;
  final String? text;
  final IconData? icon;
  final double? iconSize;
  final Color? iconColor;
  final Color? backgroundColor;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null;
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      backgroundImage: hasImage ? NetworkImage(imageUrl!) : null,
      child: hasImage
          ? null
          : icon != null
          ? Icon(icon, size: iconSize, color: iconColor)
          : Text(text!, style: textStyle),
    );
  }
}
