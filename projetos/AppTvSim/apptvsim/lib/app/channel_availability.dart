/// Libera novamente o launcher e os parceiros quando o produto estiver pronto.
/// Os canais e suas implementações continuam preservados.
abstract final class ChannelAvailability {
  static const partnerSelectionEnabled = false;
  static const primarySlug = 'tv-sim-brasil';

  static bool allows(String slug) =>
      partnerSelectionEnabled || slug == primarySlug;
}
