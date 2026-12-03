import 'package:apptvsim/features/shorts/data/models/short_video.dart';
import 'package:apptvsim/features/shorts/presentation/widgets/short_page_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

class _Video extends VideoPlayerController {
  _Video(Size size)
    : super.networkUrl(Uri.parse('https://example.com/short.mp4')) {
    value = VideoPlayerValue(
      duration: const Duration(seconds: 23),
      size: size,
      isInitialized: true,
    );
  }
}

const _short = ShortVideo(
  id: 'short',
  videoUrl: '',
  durationSeconds: 23,
  likesCount: 0,
  viewsCount: 0,
  commentsCount: 0,
  userLiked: false,
);

void main() {
  for (final source in [const Size(1080, 1920), const Size(1920, 1080)]) {
    testWidgets('one clipped texture covers viewport after resizing: $source', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final video = _Video(source);
      for (final viewport in [
        const Size(393, 852),
        const Size(852, 393),
        const Size(393, 852),
      ]) {
        tester.view.physicalSize = viewport;
        await tester.pumpWidget(
          MaterialApp(
            home: ShortVideoSurface(
              short: _short,
              controller: video,
              motion: const AlwaysStoppedAnimation(0),
              failed: false,
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(VideoPlayer), findsOneWidget);
        expect(find.byType(FittedBox), findsNothing);
        final clip = find.byKey(const ValueKey('short-video-viewport'));
        expect(tester.getSize(clip), viewport);
        final textureRect = tester.getRect(find.byType(VideoPlayer));
        final viewportRect = tester.getRect(clip);
        expect(textureRect.width, greaterThanOrEqualTo(viewport.width - 0.01));
        expect(
          textureRect.height,
          greaterThanOrEqualTo(viewport.height - 0.01),
        );
        expect(textureRect.center.dx, closeTo(viewportRect.center.dx, 0.01));
        expect(textureRect.center.dy, closeTo(viewportRect.center.dy, 0.01));
        expect(
          textureRect.width / textureRect.height,
          closeTo(source.aspectRatio, 0.001),
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await video.dispose();
    });
  }
}
