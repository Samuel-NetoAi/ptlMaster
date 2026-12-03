import 'package:flutter/material.dart';

import 'app_chrome_colors.dart';
import 'channel_palette_generator.dart';

/// Identidade visual variável de um canal.
///
/// O contrato contém somente marca e cores. Medidas, proporções e geometria
/// pertencem a [ChannelLayoutTokens] e não devem variar por tenant.
@immutable
class ChannelAppearance extends ThemeExtension<ChannelAppearance> {
  const ChannelAppearance({
    required this.logoSource,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.onPrimary,
    required this.indicator,
    required this.fontFamily,
  });

  final String logoSource;
  final Color primary;
  final Color secondary;
  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color onPrimary;
  final Color indicator;
  final String fontFamily;

  static const tvSimPrimary = Color(0xFF17C984);
  static const tvSimSecondary = Color(0xFF3FD89B);
  static const tvSimBackground = Colors.black;
  static const tvSimSurface = Color(0xFF24272B);
  static const tvSimTextPrimary = Color(0xFFFFFFFF);
  static const tvSimTextSecondary = Color(0xFF9BA7A1);
  static const tvSimBorder = Color(0xFF303734);
  static const tvSimOnPrimary = Color(0xFF0B0F0D);

  /// Identidade canônica usada pelo carro-chefe e como fallback seguro.
  static const tvSimBrasil = ChannelAppearance(
    logoSource: 'assets/images/app_icon-removebg.png',
    primary: tvSimPrimary,
    secondary: tvSimSecondary,
    background: tvSimBackground,
    surface: tvSimSurface,
    textPrimary: tvSimTextPrimary,
    textSecondary: tvSimTextSecondary,
    border: tvSimBorder,
    onPrimary: tvSimOnPrimary,
    indicator: tvSimPrimary,
    fontFamily: 'Roboto',
  );

  /// Converte configuração externa sem permitir que valores ausentes ou
  /// inválidos quebrem a renderização. Cada token inválido volta isoladamente
  /// ao valor correspondente de [fallback].
  factory ChannelAppearance.fromHex({
    required String? logoSource,
    required String? primary,
    required String? secondary,
    required String? background,
    required String? surface,
    required String? textPrimary,
    required String? textSecondary,
    required String? border,
    String? onPrimary,
    String? indicator,
    String? fontFamily,
    ChannelAppearance fallback = tvSimBrasil,
  }) {
    return ChannelAppearance(
      logoSource: logoSource == null || logoSource.trim().isEmpty
          ? fallback.logoSource
          : logoSource,
      primary: _parseHex(primary, fallback.primary),
      secondary: _parseHex(secondary, fallback.secondary),
      background: _parseHex(background, fallback.background),
      surface: _parseHex(surface, fallback.surface),
      textPrimary: _parseHex(textPrimary, fallback.textPrimary),
      textSecondary: _parseHex(textSecondary, fallback.textSecondary),
      border: _parseHex(border, fallback.border),
      onPrimary: _parseHex(onPrimary, fallback.onPrimary),
      indicator: _parseHex(indicator, fallback.indicator),
      fontFamily: fontFamily == null || fontFamily.trim().isEmpty
          ? fallback.fontFamily
          : fontFamily,
    );
  }

  /// Converte a paleta calculada no cadastro para o contrato consumido pela
  /// interface. A extração da imagem não acontece durante a renderização.
  factory ChannelAppearance.fromGeneratedPalette({
    required String logoSource,
    required ChannelGeneratedPalette palette,
    String fontFamily = 'Roboto',
  }) {
    return ChannelAppearance(
      logoSource: logoSource,
      primary: palette.primary,
      secondary: palette.secondary,
      background: palette.background,
      surface: palette.surface,
      textPrimary: palette.textPrimary,
      textSecondary: palette.textSecondary,
      border: palette.border,
      onPrimary: palette.onPrimary,
      indicator: palette.indicator,
      fontFamily: fontFamily,
    );
  }

  ColorScheme toDarkColorScheme() {
    return toColorScheme(brightness: Brightness.dark);
  }

  /// Ajusta o brilho semântico do esquema à luminosidade do fundo publicado,
  /// preservando o contraste de ícones e controles da identidade do canal.
  ColorScheme toColorScheme({Brightness? brightness}) {
    final resolvedBrightness =
        brightness ??
        (background.computeLuminance() > 0.55
            ? Brightness.light
            : Brightness.dark);
    return ColorScheme.fromSeed(
      seedColor: primary,
      brightness: resolvedBrightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondary,
      onSecondary: background,
      surface: surface,
      onSurface: textPrimary,
      outline: border,
      onSurfaceVariant: textSecondary,
    );
  }

  @override
  ChannelAppearance copyWith({
    String? logoSource,
    Color? primary,
    Color? secondary,
    Color? background,
    Color? surface,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? onPrimary,
    Color? indicator,
    String? fontFamily,
  }) {
    return ChannelAppearance(
      logoSource: logoSource ?? this.logoSource,
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      onPrimary: onPrimary ?? this.onPrimary,
      indicator: indicator ?? this.indicator,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  @override
  ChannelAppearance lerp(ChannelAppearance? other, double t) {
    if (other == null) return this;
    return ChannelAppearance(
      logoSource: t < 0.5 ? logoSource : other.logoSource,
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      indicator: Color.lerp(indicator, other.indicator, t)!,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
    );
  }

  static Color _parseHex(String? value, Color fallback) {
    if (value == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value)) {
      return fallback;
    }
    return Color(int.parse('FF${value.substring(1)}', radix: 16));
  }
}

/// Valores estruturais imutáveis derivados da referência TV Sim Brasil.
///
/// Eles ficam separados da marca para impedir que a troca de tenant altere a
/// construção da interface. As etapas seguintes substituirão números locais
/// por estes tokens progressivamente.
abstract final class ChannelLayoutTokens {
  /// Família tipográfica canônica do aplicativo. A marca de cada canal pode
  /// alterar cores e logos, mas não a tipografia estrutural da interface.
  static const appFontFamily = 'Roboto';

  static const contentHorizontalPadding = 18.0;
  static const shelfHorizontalPadding = 14.0;
  static const sectionSpacing = 20.0;

  /// O modelo desktop usa 76vw × 78vh. Na Home mobile, 0,64 amplia o destaque
  /// para baixo e dá mais espaço à arte, ao vídeo e aos metadados sobrepostos.
  static const heroAspectRatio = 0.73;

  /// No app o destaque é full-bleed: alcança as duas laterais da tela.
  static const heroViewportFraction = 1.0;
  static const heroCardRadius = 0.0;
  static const carouselCardRadius = 8.0;
  static const cardRadius = 16.0;
  static const posterCardRadius = 6.0;
  static const shelfTitleSize = 15.0;
  static const heroTitleShortSize = 28.0;
  static const heroTitleMediumSize = 25.0;
  static const heroTitleLongSize = 22.0;
  static const heroBadgeTextSize = 12.5;
  static const heroMetadataTextSize = 12.0;
  static const continueCardTitleSize = 12.5;
  static const cardBorderWidth = 1.0;
  static const shelfTitleBottomSpacing = 8.0;
  static const shelfCardSpacing = 8.0;
  static const posterAspectRatio = 2 / 3;
  static const posterCardWidth = 110.0;
  static const posterCardHeight = posterCardWidth / posterAspectRatio;
  static const posterShelfHeight = posterCardHeight + 4;
  static const topTenTitleAsset = 'assets/images/top_10_title.png';
  static const topTenTitleHeight = 42.0;
  static const topTenTopSpacing = 0.0;
  static const topTenTitleBottomSpacing = 8.0;
  static const topTenCardSpacing = 12.0;
  static const topTenCardWidth = topTenPosterLeftOffset + topTenPosterWidth;
  static const topTenDoubleDigitCardWidth =
      topTenDoubleDigitPosterLeftOffset + topTenPosterWidth;
  static const topTenPosterWidth = 280.0;
  static const topTenPosterLeftOffset = 46.0;
  static const topTenDoubleDigitPosterLeftOffset = 64.0;
  static const topTenPosterHeight = topTenPosterWidth * 9 / 16;
  static const topTenMetadataHeight = 48.0;
  static const topTenShelfHeight = topTenPosterHeight + topTenMetadataHeight;
  static const topTenRankAssets = [
    'assets/images/top_1.png',
    'assets/images/top_2.png',
    'assets/images/top_3.png',
    'assets/images/top_4.png',
    'assets/images/top_5.png',
    'assets/images/top_6.png',
    'assets/images/top_7.png',
    'assets/images/top_8.png',
    'assets/images/top_9.png',
    'assets/images/top_10.png',
  ];
  static const topTenRankHeight = 100.0;
  static const topTenRankSingleDigitWidth = 76.0;
  static const topTenRankDoubleDigitWidth = 110.0;
  static const topTenRankBottomOffset = topTenMetadataHeight + 4;
  static const continueCardWidth = 238.0;
  static const continueShelfHeight = 154.0;
  static const categoryBarHeight = 32.0;
  static const categoryTopPadding = 18.0;
  static const categoryBottomPadding = 10.0;
  static const categoryTabSpacing = 22.0;
  static const categoryTextSize = 14.5;
  static const categoryIndicatorHeight = 2.0;
  static const bottomBarRadius = 999.0;

  /// PLACEHOLDER (Claude, 2026-08-07): o teste de `channel_appearance_test`
  /// já esperava este token (parte do push do Samuel), mas nada o definia.
  /// Exceção deliberada ao princípio de "sem cor" desta classe — espelha
  /// [AppChromeColors.darkBackground] (tema escuro canônico).
  static const bottomBarSurface = AppChromeColors.darkBackground;

  /// Tamanho padrão da logo no cabeçalho — mesmo valor pra todo canal/
  /// parceiro, já que todos passam pelo [AppTopBar] compartilhado.
  static const headerLogoRowHeight = 52.0;
  static const headerLogoMaxWidth = 140.0;
  static const headerLogoMaxHeight = 52.0;

  /// Tamanho padrão dos ícones de botão de ação — mesmo valor no rail do
  /// Explorar e nos itens do bottom bar, pra não ter dois tamanhos de ícone
  /// convivendo nas mesmas telas.
  static const actionIconSize = 22.0;
}
