import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'poster_title_preview.dart';
import 'package:apptvsim/app/network/api_config.dart';

/// Shared image loading for title artwork in Home and content details.
///
/// While the artwork loads, an empty [placeholder] holds its place: the text
/// [fallback] only appears if the image fails, so the title never flashes as
/// plain text before the logo shows up. Network artwork is cached on disk.
class TitleArtworkImage extends StatelessWidget {
  const TitleArtworkImage({
    required this.source,
    required this.fallback,
    this.alignment = Alignment.centerLeft,
    this.placeholder = const SizedBox.expand(),
    super.key,
  });

  final String source;
  final Widget fallback;
  final Alignment alignment;
  final Widget placeholder;

  /// Test seam: swaps the disk-cached provider (which needs platform plugins)
  /// for a plain one, keeping the same loading/error contract.
  @visibleForTesting
  static ImageProvider Function(String url)? debugNetworkProvider;

  /// Downloads title artwork to the disk cache ahead of time, so opening a
  /// program finds the logo ready instead of waiting on the network.
  static void prefetch(Iterable<String?> sources) {
    for (final source in sources) {
      final value = source?.trim() ?? '';
      if (!value.startsWith('https://') && !value.startsWith('http://')) {
        continue;
      }
      // Resolving the provider without a widget downloads the file to the
      // disk cache and decodes it into Flutter's in-memory ImageCache.
      final stream = CachedNetworkImageProvider(
        ApiConfig.resolveMediaUrl(value),
      ).resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, _) => stream.removeListener(listener),
        onError: (_, _) => stream.removeListener(listener),
      );
      stream.addListener(listener);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget frame(BuildContext context, Widget child, int? index, bool sync) =>
        sync || index != null ? child : placeholder;
    Widget error(BuildContext context, Object error, StackTrace? stack) =>
        fallback;
    if (kDebugMode &&
        source == 'asset:assets/images/shark-tank-poster-title-preview.jpg') {
      return PosterTitlePreview(fallback: fallback, alignment: alignment);
    }
    final isNetwork =
        source.startsWith('https://') || source.startsWith('http://');
    final image = isNetwork
        ? debugNetworkProvider != null
              ? Image(
                  image: debugNetworkProvider!(
                    ApiConfig.resolveMediaUrl(source),
                  ),
                  fit: BoxFit.contain,
                  alignment: alignment,
                  frameBuilder: frame,
                  errorBuilder: error,
                )
              : CachedNetworkImage(
                  imageUrl: ApiConfig.resolveMediaUrl(source),
                  fit: BoxFit.contain,
                  alignment: alignment,
                  fadeInDuration: const Duration(milliseconds: 120),
                  fadeOutDuration: Duration.zero,
                  placeholder: (_, _) => placeholder,
                  errorWidget: (_, _, _) => fallback,
                )
        : Image.asset(
            source.startsWith('asset:') ? source.substring(6) : source,
            fit: BoxFit.contain,
            alignment: alignment,
            frameBuilder: frame,
            errorBuilder: error,
          );
    // The local preview uses an opaque black export to avoid extraction damage
    // to white letter strokes. Key black in rendering, preserving RGB and purple.
    // Catalog PNG/WebP files already carry alpha and do not use this operation.
    if (kDebugMode &&
        source == 'asset:assets/images/jerusa-title-preview-opaque.png') {
      return ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          1,
          1,
          1,
          0,
          0,
        ]),
        child: image,
      );
    }
    return image;
  }
}
