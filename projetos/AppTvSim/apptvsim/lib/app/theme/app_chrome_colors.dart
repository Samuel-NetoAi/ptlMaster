import 'package:flutter/material.dart';

/// Cores fixas do conteúdo e da navegação canônica no tema escuro único.
abstract final class AppChromeColors {
  /// Progresso de conteúdo já assistido. É intencionalmente fixo entre
  /// canais e modos, assim como os controles do player.
  static const watchedProgress = Colors.white;
  static const watchedProgressTrack = Color(0xFF666666);

  static const darkBackground = Colors.black;
  static const darkForeground = Colors.white;

  static Color background(BuildContext context) => darkBackground;

  static Color foreground(BuildContext context) => darkForeground;
}
