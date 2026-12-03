/// Catalog artwork takes precedence. Known bundled artwork is only a fallback
/// for records whose program identity has been confirmed by UUID.
abstract final class TemporaryProgramArtwork {
  static const jerusaId = 'c7e9f514-3c85-453c-94ab-1a537581f5c0';
  static const teContoId = '105776ec-fb6b-4add-a36e-cdd4954b820f';
  static const jerusaEpisodeId = '7e778645-d0ce-438a-beb6-8bdb20f99491';
  static const teContoEpisodeId = '35e420ab-02b9-475f-9b61-cf7a6d86290a';

  // This exact poster was visually checked; do not assume every image for the
  // same program contains a wordmark (episode frames often do not).
  static bool hasEmbeddedTitle(String id, String artwork) =>
      id == jerusaId &&
      (artwork == 'asset:assets/images/Capas-04.png' ||
          artwork ==
              'https://api-streaming.tvsimbrasil.com.br/storage/images/content/c7e9f514-3c85-453c-94ab-1a537581f5c0/2RpmmaQGXiKmLgUynzsgOIoILJCjpuu0D70CUoYX.png');

  /// Crop travel (-1 = top, 1 = bottom), independent of ranking position.
  /// This portrait needs a higher crop to keep the face and wordmark together.
  static double landscapeCropY(String artwork) {
    final source = artwork.trim();
    if (source == 'asset:assets/images/Capas-04.png' ||
        source ==
            'https://api-streaming.tvsimbrasil.com.br/storage/images/content/c7e9f514-3c85-453c-94ab-1a537581f5c0/2RpmmaQGXiKmLgUynzsgOIoILJCjpuu0D70CUoYX.png') {
      return -0.45;
    }
    return 0;
  }

  static String resolve(String id, String original) {
    final artwork = original.trim();
    if (artwork.isNotEmpty && !artwork.startsWith('sample-cover:')) {
      return artwork;
    }
    return switch (id) {
      jerusaId || jerusaEpisodeId => 'asset:assets/images/Capas-04.png',
      _ => '',
    };
  }
}
