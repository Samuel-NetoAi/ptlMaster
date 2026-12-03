import 'package:flutter/material.dart';
import '../../../../app/widgets/title_artwork_image.dart';

/// Uses the program's approved title artwork, preserving its original ratio.
/// The catalog title remains the accessible name and the loading/error fallback.
class ProgramTitleArtwork extends StatelessWidget {
  const ProgramTitleArtwork({required this.title, this.imageUrl, super.key});

  final String title;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: Colors.white,
        fontSize: 26,
        height: 1,
        fontWeight: FontWeight.w900,
        shadows: const [
          Shadow(color: Colors.black87, offset: Offset(0, 1), blurRadius: 8),
        ],
      ),
    );
    final source = imageUrl?.trim() ?? '';
    final isAsset = source.startsWith('asset:assets/images/');
    final url = Uri.tryParse(source);
    if (!isAsset &&
        (url == null ||
            !['https', 'http'].contains(url.scheme) ||
            url.host.isEmpty)) {
      return text;
    }
    return Semantics(
      label: title,
      image: true,
      child: ExcludeSemantics(
        // Fixed slot: the layout below doesn't jump when the logo arrives.
        child: SizedBox(
          width: 300,
          height: 96,
          child: TitleArtworkImage(
            source: source,
            fallback: Align(alignment: Alignment.bottomLeft, child: text),
            alignment: Alignment.bottomLeft,
          ),
        ),
      ),
    );
  }
}
