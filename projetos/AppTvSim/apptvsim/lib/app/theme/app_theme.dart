import 'package:flutter/material.dart';

import 'channel_appearance.dart';

class AppTheme {
  const AppTheme._();

  /// Contraste escuro usado em ícones/texto/spinners sobre o verde
  /// primário (ex.: botões cheios, badges de play) — não é o `onPrimary`
  /// padrão do ColorScheme (que cai pra preto puro), é um tom próprio já
  /// espalhado pelo app.
  static const onPrimaryAccent = ChannelAppearance.tvSimOnPrimary;

  static ThemeData dark({
    ChannelAppearance appearance = ChannelAppearance.tvSimBrasil,
  }) {
    final background = appearance.background;
    const navSurface = Color(0xFF17191C);
    final surface = appearance.surface;
    final primary = appearance.primary;
    final text = appearance.textPrimary;
    final mutedText = appearance.textSecondary;
    final subtleBorder = appearance.border;

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: appearance.toColorScheme().copyWith(
        outlineVariant: mutedText,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: navSurface,
        indicatorColor: appearance.indicator.withValues(alpha: 0.08),
        surfaceTintColor: Colors.transparent,
        height: 74,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : mutedText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? primary : mutedText, size: 28);
        }),
      ),
      fontFamily: ChannelLayoutTokens.appFontFamily,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        centerTitle: false,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: text,
          fontSize: 32,
          fontWeight: FontWeight.w800,
        ),
        titleLarge: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(color: text, fontSize: 16),
        bodyMedium: TextStyle(color: mutedText, fontSize: 14),
      ),
      cardTheme: CardThemeData(color: surface),
      extensions: [appearance],
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        hintStyle: TextStyle(color: mutedText, fontSize: 16),
        labelStyle: TextStyle(color: mutedText, fontWeight: FontWeight.w600),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 22,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: subtleBorder, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: background,
          minimumSize: const Size.fromHeight(72),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size.fromHeight(70),
          side: BorderSide(color: subtleBorder, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
