import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Debug trial: render the exact title region of the original Shark Tank poster.
/// No generated lettering or modified source image is required.
class PosterTitlePreview extends StatefulWidget {
  const PosterTitlePreview({
    required this.fallback,
    required this.alignment,
    super.key,
  });
  final Widget fallback;
  final Alignment alignment;

  @override
  State<PosterTitlePreview> createState() => _PosterTitlePreviewState();
}

class _PosterTitlePreviewState extends State<PosterTitlePreview> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ui.Codec? codec;
    try {
      final bytes = await rootBundle.load(
        'assets/images/shark-tank-poster-title-preview.jpg',
      );
      codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (_) {
      // Leave the catalog title visible when the preview file cannot load.
    } finally {
      codec?.dispose();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return widget.fallback;
    return FittedBox(
      fit: BoxFit.contain,
      alignment: widget.alignment,
      child: SizedBox(
        width: 207,
        height: 170,
        child: CustomPaint(painter: _PosterTitlePainter(image)),
      ),
    );
  }
}

class _PosterTitlePainter extends CustomPainter {
  const _PosterTitlePainter(this.image);
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    // Exact title area of the 415×738 catalog poster. Yellow stays opaque;
    // the teal sky is keyed out. Restrict this treatment to this known source.
    final source = Rect.fromLTWH(
      image.width * 112 / 415,
      image.height * 31 / 738,
      image.width * 207 / 415,
      image.height * 170 / 738,
    );
    final paint = Paint()
      ..filterQuality = FilterQuality.high
      ..colorFilter = const ColorFilter.matrix([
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
        -2,
        0,
        -89.25,
      ]);
    canvas.drawImageRect(image, source, Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_PosterTitlePainter oldDelegate) =>
      oldDelegate.image != image;
}
