import 'app_chrome_colors.dart';

abstract final class ChannelLayoutTokens {
  static const appFontFamily = 'Roboto';

  static const contentHorizontalPadding = 18.0;
  static const shelfHorizontalPadding = 14.0;
  static const sectionSpacing = 20.0;

  static const heroAspectRatio = 0.73;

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

  static const bottomBarSurface = AppChromeColors.darkBackground;

  static const headerLogoRowHeight = 52.0;
  static const headerLogoMaxWidth = 140.0;
  static const headerLogoMaxHeight = 52.0;

  static const actionIconSize = 22.0;
}
