import 'package:flutter/material.dart';

import 'channel_appearance.dart';

class PartnerThemeValues extends ThemeExtension<PartnerThemeValues> {
  const PartnerThemeValues({
    required this.border,
    required this.textSecondary,
    required this.radius,
  });

  final Color border;
  final Color textSecondary;
  final double radius;

  @override
  PartnerThemeValues copyWith({
    Color? border,
    Color? textSecondary,
    double? radius,
  }) {
    return PartnerThemeValues(
      border: border ?? this.border,
      textSecondary: textSecondary ?? this.textSecondary,
      radius: radius ?? this.radius,
    );
  }

  @override
  PartnerThemeValues lerp(PartnerThemeValues? other, double t) {
    if (other == null) return this;
    return PartnerThemeValues(
      border: Color.lerp(border, other.border, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      radius: radius + (other.radius - radius) * t,
    );
  }
}

class PartnerThemeEngine {
  const PartnerThemeEngine._();

  static ThemeData build(ThemeData base, ChannelAppearance appearance) {
    final colorScheme = appearance.toColorScheme();
    final outlinedStyle =
        base.outlinedButtonTheme.style?.copyWith(
          foregroundColor: WidgetStatePropertyAll(appearance.textPrimary),
          iconColor: WidgetStatePropertyAll(appearance.textPrimary),
          side: WidgetStatePropertyAll(
            BorderSide(color: appearance.border, width: 2),
          ),
        ) ??
        OutlinedButton.styleFrom(
          foregroundColor: appearance.textPrimary,
          side: BorderSide(color: appearance.border, width: 2),
        );
    final elevatedStyle =
        base.elevatedButtonTheme.style?.copyWith(
          backgroundColor: WidgetStatePropertyAll(appearance.primary),
          foregroundColor: WidgetStatePropertyAll(appearance.onPrimary),
          iconColor: WidgetStatePropertyAll(appearance.onPrimary),
        ) ??
        ElevatedButton.styleFrom(
          backgroundColor: appearance.primary,
          foregroundColor: appearance.onPrimary,
        );

    return base.copyWith(
      scaffoldBackgroundColor: appearance.background,
      colorScheme: colorScheme,
      iconTheme: base.iconTheme.copyWith(color: appearance.textPrimary),
      primaryIconTheme: base.primaryIconTheme.copyWith(
        color: appearance.textPrimary,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: (base.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
          foregroundColor: WidgetStatePropertyAll(appearance.textPrimary),
          iconColor: WidgetStatePropertyAll(appearance.textPrimary),
        ),
      ),
      textTheme: base.textTheme.apply(
        fontFamily: ChannelLayoutTokens.appFontFamily,
        bodyColor: appearance.textPrimary,
        displayColor: appearance.textPrimary,
      ),
      cardTheme: base.cardTheme.copyWith(color: appearance.surface),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: appearance.primary,
          foregroundColor: appearance.onPrimary,
          disabledBackgroundColor: appearance.border,
          disabledForegroundColor: appearance.textSecondary,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: elevatedStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: outlinedStyle),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: appearance.primary),
      ),
      extensions: [
        ...base.extensions.values.where(
          (extension) =>
              extension is! ChannelAppearance &&
              extension is! PartnerThemeValues,
        ),
        appearance,
        PartnerThemeValues(
          border: appearance.border,
          textSecondary: appearance.textSecondary,
          radius: ChannelLayoutTokens.cardRadius,
        ),
      ],
    );
  }
}
