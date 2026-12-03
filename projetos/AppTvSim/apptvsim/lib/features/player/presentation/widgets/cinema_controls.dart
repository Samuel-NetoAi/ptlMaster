import 'dart:async';
import 'dart:math' as math;

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Retrato: comandos abaixo do vídeo. Paisagem: comandos sobre o vídeo.
class CinemaControls extends StatefulWidget {
  const CinemaControls({
    required this.title,
    required this.subtitle,
    required this.onClose,
    required this.onOptions,
    required this.onCast,
    this.onEpisodes,
    super.key,
  });

  final String Function() title;
  final String? Function() subtitle;
  final VoidCallback onClose;
  final VoidCallback onOptions;
  final VoidCallback? onCast;
  final VoidCallback? onEpisodes;

  @override
  State<CinemaControls> createState() => _CinemaControlsState();
}

class _CinemaControlsState extends State<CinemaControls> {
  Timer? _timer;
  bool _visible = true;
  bool _choosingSpeed = false;

  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  void _armTimer() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 4), () {
      if (mounted &&
          !_choosingSpeed &&
          ChewieController.of(context).videoPlayerController.value.isPlaying) {
        setState(() => _visible = false);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _seek(VideoPlayerController video, int seconds) {
    final end = video.value.duration.inMilliseconds;
    final target = (video.value.position.inMilliseconds + seconds * 1000).clamp(
      0,
      end,
    );
    unawaited(video.seekTo(Duration(milliseconds: target)));
    _armTimer();
  }

  String _time(Duration value) {
    final seconds = math.max(0, value.inSeconds);
    final minutes = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return seconds >= 3600
        ? '${seconds ~/ 3600}:$minutes:$remainder'
        : '$minutes:$remainder';
  }

  Future<void> _chooseSpeed(VideoPlayerController video) async {
    _timer?.cancel();
    _choosingSpeed = true;
    try {
      final speed = await showModalBottomSheet<double>(
        context: context,
        backgroundColor: const Color(0xFF17191D),
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Velocidade de reprodução',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ),
                for (final speed in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                  ListTile(
                    title: Text(
                      speed == 1 ? 'Normal (1x)' : '${speed}x',
                      style: const TextStyle(color: Colors.white),
                    ),
                    trailing: speed == video.value.playbackSpeed
                        ? const Icon(Icons.check, color: Colors.white)
                        : null,
                    onTap: () => Navigator.pop(context, speed),
                  ),
              ],
            ),
          ),
        ),
      );
      if (mounted && speed != null) await video.setPlaybackSpeed(speed);
    } finally {
      _choosingSpeed = false;
      if (mounted) _armTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final chewie = ChewieController.of(context);
    final video = chewie.videoPlayerController;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: video,
      builder: (context, value, _) {
        if (value.hasError) {
          return Stack(
            fit: StackFit.expand,
            children: [
              chewie.errorBuilder?.call(
                    context,
                    value.errorDescription ?? '',
                  ) ??
                  const Center(
                    child: Text('Não foi possível reproduzir o vídeo.'),
                  ),
              Positioned(
                top: 0,
                left: 0,
                child: IconButton(
                  onPressed: widget.onClose,
                  tooltip: 'Fechar vídeo',
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          );
        }
        final visible = _visible || !value.isPlaying || value.hasError;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            setState(() => _visible = !visible);
            _armTimer();
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final portrait = constraints.maxHeight > constraints.maxWidth;
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              final aspect = value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
              final videoHeight = math.min(height, width / aspect);
              final videoBottom = (height + videoHeight) / 2;
              final progressTop = portrait
                  ? math.min(videoBottom + 24, height - 172)
                  : height - 68;
              final playbackTop = portrait
                  ? progressTop + 58
                  : (height - 64) / 2;
              final compact = height < 300;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (value.isBuffering && !value.hasError)
                    const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  IgnorePointer(
                    ignoring: !visible,
                    child: AnimatedOpacity(
                      opacity: visible ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xA6000000),
                                  Colors.transparent,
                                  Colors.transparent,
                                  Color(0xA6000000),
                                ],
                                stops: [0, 0.28, 0.65, 1],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 8,
                            right: 8,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _button(
                                      Icons.close,
                                      'Fechar vídeo',
                                      widget.onClose,
                                    ),
                                    const Spacer(),
                                    if (widget.onCast != null)
                                      _button(
                                        Icons.cast,
                                        'Transmitir para a TV',
                                        widget.onCast!,
                                      ),
                                    IconButton(
                                      tooltip: 'Velocidade de reprodução',
                                      onPressed: () => _chooseSpeed(video),
                                      icon: Text(
                                        '${value.playbackSpeed.toStringAsFixed(value.playbackSpeed % 1 == 0 ? 0 : 2)}x',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    _button(
                                      Icons.settings_outlined,
                                      'Opções de reprodução',
                                      widget.onOptions,
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.title(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: compact ? 14 : 19,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (widget.subtitle()
                                          case final subtitle?)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 5,
                                          ),
                                          child: Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: compact ? 10 : 12,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: playbackTop,
                            left: 0,
                            right: 0,
                            child: Row(
                              key: const ValueKey('cinema-playback-row'),
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _button(
                                  Icons.replay_10,
                                  'Voltar 10 segundos',
                                  () => _seek(video, -10),
                                  size: 30,
                                ),
                                const SizedBox(width: 22),
                                SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: const Color(0x557D8C9A),
                                      foregroundColor: Colors.white,
                                    ),
                                    tooltip: value.isPlaying
                                        ? 'Pausar'
                                        : 'Reproduzir',
                                    iconSize: 42,
                                    onPressed: () {
                                      unawaited(
                                        value.isPlaying
                                            ? video.pause()
                                            : video.play(),
                                      );
                                      _armTimer();
                                    },
                                    icon: Icon(
                                      value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 22),
                                _button(
                                  Icons.forward_10,
                                  'Avançar 10 segundos',
                                  () => _seek(video, 10),
                                  size: 30,
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            top: progressTop,
                            left: 20,
                            right: 20,
                            child: Column(
                              key: const ValueKey('cinema-progress'),
                              children: [
                                VideoProgressIndicator(
                                  video,
                                  allowScrubbing: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  colors: const VideoProgressColors(
                                    playedColor: Colors.white,
                                    bufferedColor: Colors.white38,
                                    backgroundColor: Colors.white24,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      _time(value.position),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '-${_time(value.duration - value.position)}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (widget.onEpisodes != null)
                            Positioned(
                              bottom: portrait ? 20 : 0,
                              left: 16,
                              right: 12,
                              child: Row(
                                mainAxisAlignment: portrait
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.start,
                                children: [
                                  if (widget.onEpisodes != null)
                                    TextButton.icon(
                                      onPressed: widget.onEpisodes,
                                      icon: const Icon(
                                        Icons.video_library_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Episódios'),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          // Last in the stack: progress/episode controls cannot
                          // intercept the fullscreen button's touch target.
                          Positioned(
                            top: math.max(
                              0,
                              math.min(videoBottom - 48, progressTop - 56),
                            ),
                            right: 12,
                            child: SizedBox.square(
                              key: const ValueKey('cinema-fullscreen-target'),
                              dimension: 48,
                              child: IconButton(
                                tooltip: 'Alternar tela cheia',
                                onPressed: () {
                                  _armTimer();
                                  chewie.toggleFullScreen();
                                },
                                icon: Icon(
                                  chewie.isFullScreen
                                      ? Icons.fullscreen_exit
                                      : Icons.fullscreen,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _button(
    IconData icon,
    String label,
    VoidCallback onPressed, {
    double size = 22,
  }) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    icon: Icon(icon, color: Colors.white, size: size),
  );
}
