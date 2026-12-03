import 'package:flutter/foundation.dart';

/// Local visual trial only; the published catalog and release build stay API-owned.
abstract final class ProgramTitlePreview {
  static const _enabled =
      kDebugMode && bool.fromEnvironment('ENABLE_CATALOG_PREVIEWS');
  static const jerusaId = 'c7e9f514-3c85-453c-94ab-1a537581f5c0';
  static const sharkIds = {
    '8b801d01-02a1-4177-8d5a-b23367e28a25',
    '92f6041b-959c-406c-a3d0-3a5f5dbd08ed',
  };
  static const sharkTitleAsset =
      'asset:assets/images/shark-tank-poster-title-preview.jpg';
  static const sharkHeroAsset =
      'asset:assets/images/shark-tank-hero-preview.png';
  static const titleAsset =
      'asset:assets/images/jerusa-title-preview-opaque.png';
  static const heroAsset = 'asset:assets/images/jerusa-hero-preview.png';

  static String? title(String id, String? original) {
    final source = original?.trim();
    if (source != null && source.isNotEmpty) return source;
    if (!_enabled) return null;
    if (id == jerusaId) return titleAsset;
    if (sharkIds.contains(id)) return sharkTitleAsset;
    return null;
  }

  static String hero(String id, String original, String? titleSource) {
    if (!_enabled) return original;
    if (id == jerusaId && titleSource == titleAsset) return heroAsset;
    if (sharkIds.contains(id) && titleSource == sharkTitleAsset) {
      return sharkHeroAsset;
    }
    return original;
  }
}
