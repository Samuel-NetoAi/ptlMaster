import '../../features/canais/domain/canal.dart';
import 'channel_appearance.dart';

/// Único ponto que converte o contrato publicado pelo backend na identidade
/// visual consumida pelos componentes compartilhados.
abstract final class ChannelThemeResolver {
  static ChannelAppearance resolve(
    Canal? canal, {
    ChannelAppearance fallback = ChannelAppearance.tvSimBrasil,
  }) {
    if (canal == null) return fallback;

    final logoSource = _logoSource(canal, fallback.logoSource);
    if (canal.theme == null) {
      return fallback.copyWith(logoSource: logoSource);
    }

    return fromConfiguration(
      canal.theme!,
      logoSource: logoSource,
      fallback: fallback,
    );
  }

  static ChannelAppearance fromConfiguration(
    CanalThemeConfiguration configuration, {
    required String logoSource,
    ChannelAppearance fallback = ChannelAppearance.tvSimBrasil,
    String fontFamily = ChannelLayoutTokens.appFontFamily,
  }) {
    final tokens = configuration.tokens;
    return ChannelAppearance.fromHex(
      logoSource: _normalizeLogoSource(logoSource),
      primary: tokens.primary,
      secondary: tokens.secondary,
      background: tokens.background,
      surface: tokens.surface,
      textPrimary: tokens.textPrimary,
      textSecondary: tokens.textSecondary,
      border: tokens.border,
      onPrimary: tokens.onPrimary,
      indicator: tokens.indicator,
      fontFamily: fontFamily,
      fallback: fallback,
    );
  }

  static String _logoSource(Canal canal, String fallback) {
    final headerLogo = canal.headerLogoUrl?.trim();
    if (headerLogo != null && headerLogo.isNotEmpty) {
      return _normalizeLogoSource(headerLogo);
    }

    // A TV Sim usa um ícone quadrado no launcher, cuja marca horizontal
    // ocupa só uma pequena parte da tela. Sem uma header_logo_url publicada,
    // o cabeçalho deve usar a arte horizontal canônica empacotada no app.
    if (canal.slug == 'tv-sim-brasil') return fallback;

    final source = canal.logoUrl;
    return source.trim().isEmpty ? fallback : _normalizeLogoSource(source);
  }

  static String _normalizeLogoSource(String source) {
    return source.startsWith('asset:') ? source.substring(6) : source;
  }
}
