import 'package:apptvsim/app/services/cast_service.dart';
import 'package:apptvsim/features/player/presentation/widgets/cinema_controls.dart';
import 'package:apptvsim/app/widgets/error_state_view.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

class _Video extends VideoPlayerController {
  _Video() : super.networkUrl(Uri.parse('https://example.com/video.mp4')) {
    value = const VideoPlayerValue(
      duration: Duration(minutes: 2),
      position: Duration(seconds: 5),
      size: Size(1920, 1080),
      isInitialized: true,
    );
  }

  @override
  Future<void> setLooping(bool looping) async {}

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    value = value.copyWith(playbackSpeed: speed);
  }

  @override
  Future<void> pause() async {
    value = value.copyWith(isPlaying: false);
  }
}

class _Chewie extends ChewieController {
  _Chewie(VideoPlayerController video, {super.errorBuilder})
    : super(videoPlayerController: video);
  int fullscreenTaps = 0;
  @override
  void toggleFullScreen() {
    fullscreenTaps++;
  }
}

void main() {
  test('Cast desativado não inicializa sessão nativa', () async {
    expect(CastService.enabled, isFalse);
    await CastService.initialize();
    expect(await CastService.sessionStream.toList(), isEmpty);
  });

  testWidgets('Cast indisponível não exibe ação e mantém controles locais', (
    tester,
  ) async {
    final video = _Video();
    final chewie = _Chewie(video);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChewieControllerProvider(
            controller: chewie,
            child: CinemaControls(
              title: () => 'Teste',
              subtitle: () => null,
              onClose: () {},
              onOptions: () {},
              onCast: null,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Transmitir para a TV'), findsNothing);
    expect(find.byKey(const ValueKey('cinema-playback-row')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    chewie.dispose();
    await video.dispose();
  });

  testWidgets('erro permite clicar no retry sem controles sobrepostos', (
    tester,
  ) async {
    final video = _Video();
    var retries = 0;
    final chewie = _Chewie(
      video,
      errorBuilder: (_, _) => ErrorStateView(
        message: 'Reprodução interrompida',
        onRetry: () => retries++,
      ),
    );
    video.value = VideoPlayerValue.erroneous('detalhe nativo privado');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChewieControllerProvider(
            controller: chewie,
            child: CinemaControls(
              title: () => 'Teste',
              subtitle: () => null,
              onClose: () {},
              onOptions: () {},
              onCast: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.byKey(const ValueKey('cinema-playback-row')), findsNothing);
    expect(find.textContaining('detalhe nativo'), findsNothing);
    await tester.tap(find.text('Tentar novamente'));
    expect(retries, 1);
    await tester.pumpWidget(const SizedBox());
    chewie.dispose();
    await video.dispose();
  });

  for (final size in [
    const Size(360, 202.5),
    const Size(844, 390),
    const Size(360, 740),
    const Size(390, 844),
  ]) {
    testWidgets('controles cabem em $size e limitam avanço e retorno', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final video = _Video();
      final chewie = _Chewie(video);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: ChewieControllerProvider(
                  controller: chewie,
                  child: CinemaControls(
                    title: () =>
                        'Um título de conteúdo muito longo para o celular',
                    subtitle: () => 'Temporada 1 • Episódio 3',
                    onClose: () {},
                    onOptions: () {},
                    onCast: () {},
                    onEpisodes: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final playback = tester.getRect(
        find.byKey(const ValueKey('cinema-playback-row')),
      );
      final progress = tester.getRect(
        find.byKey(const ValueKey('cinema-progress')),
      );
      if (size.height > size.width) {
        final videoBottom = (size.height + size.width / (16 / 9)) / 2;
        expect(progress.top, greaterThan(videoBottom));
        expect(playback.top, greaterThan(progress.bottom));
      } else {
        expect(playback.center.dy, closeTo(size.height / 2, 1));
        expect(progress.top, greaterThan(playback.bottom));
      }
      expect(
        tester
            .getTopLeft(
              find.text('Um título de conteúdo muito longo para o celular'),
            )
            .dx,
        lessThan(size.width / 4),
      );
      expect(find.byTooltip('Ativar ou silenciar áudio'), findsNothing);
      final fullscreen = tester.getRect(
        find.byKey(const ValueKey('cinema-fullscreen-target')),
      );
      expect(fullscreen.size, const Size(48, 48));
      expect(fullscreen.overlaps(progress), isFalse);
      for (final point in [
        fullscreen.center,
        fullscreen.topLeft + const Offset(4, 4),
        fullscreen.topRight + const Offset(-4, 4),
        fullscreen.bottomLeft + const Offset(4, -4),
        fullscreen.bottomRight + const Offset(-4, -4),
      ]) {
        await tester.tapAt(point);
        await tester.pump();
      }
      expect(chewie.fullscreenTaps, 5);
      await tester.tap(find.byTooltip('Voltar 10 segundos'));
      expect(video.value.position, Duration.zero);
      video.value = video.value.copyWith(
        position: const Duration(seconds: 118),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Avançar 10 segundos'));
      expect(video.value.position, const Duration(minutes: 2));
      await tester.tap(find.byTooltip('Velocidade de reprodução'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('1.5x'));
      await tester.tap(find.text('1.5x'));
      await tester.pumpAndSettle();
      expect(video.value.playbackSpeed, 1.5);
      await tester.tap(find.byTooltip('Reproduzir'));
      await tester.pump();
      expect(video.value.isPlaying, isTrue);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox());
      chewie.dispose();
    });
  }
}
