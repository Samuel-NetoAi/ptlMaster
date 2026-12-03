import 'package:apptvsim/app/widgets/title_artwork_image.dart';
import 'package:apptvsim/features/home/presentation/widgets/program_title_artwork.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('missing or invalid artwork keeps the catalog title', (
    tester,
  ) async {
    for (final url in [null, '', ' ', 'javascript:invalid']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProgramTitleArtwork(
              title: 'Título do catálogo',
              imageUrl: url,
            ),
          ),
        ),
      );
      expect(find.text('Título do catálogo'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    }
  });

  testWidgets('failed image keeps a readable title', (tester) async {
    TitleArtworkImage.debugNetworkProvider = NetworkImage.new;
    addTearDown(() => TitleArtworkImage.debugNetworkProvider = null);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProgramTitleArtwork(
            title: 'Título do catálogo',
            imageUrl: 'https://example.com/title.png',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Título do catálogo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading artwork never flashes the plain-text title', (
    tester,
  ) async {
    TitleArtworkImage.debugNetworkProvider = (_) => const _PendingImage();
    addTearDown(() => TitleArtworkImage.debugNetworkProvider = null);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProgramTitleArtwork(
            title: 'Título do catálogo',
            imageUrl: 'https://example.com/title.png',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Título do catálogo'), findsNothing);
  });
}

/// An image that stays loading forever.
class _PendingImage extends ImageProvider<_PendingImage> {
  const _PendingImage();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PendingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}
