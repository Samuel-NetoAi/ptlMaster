import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../features/home/data/models/content_card.dart';
import '../features/player/presentation/widgets/cinema_controls.dart';
import 'demo_library.dart';

class ShowcasePlayer extends StatefulWidget {
  const ShowcasePlayer({
    super.key,
    required this.content,
    required this.library,
    this.episode = 0,
  });
  final ContentCard content;
  final DemoLibrary library;
  final int episode;
  @override
  State<ShowcasePlayer> createState() => _ShowcasePlayerState();
}

class _ShowcasePlayerState extends State<ShowcasePlayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  bool _failed = false;
  int _lastSaved = -1;
  int _generation = 0;
  int _baselinePosition = 0;
  bool _interacted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final generation = ++_generation;
    final video = VideoPlayerController.asset('assets/media/demo.mp4');
    _video = video;
    try {
      await video.initialize();
      if (!mounted || generation != _generation) return;
      final resume = widget.library
          .progress(widget.content.id, widget.episode)
          .resumePositionSeconds;
      _baselinePosition = resume;
      _interacted = false;
      _lastSaved = -1;
      await video.seekTo(Duration(seconds: resume));
      if (!mounted || generation != _generation) return;
      _chewie = ChewieController(
        videoPlayerController: video,
        autoPlay: false,
        showControls: true,
        allowFullScreen: false,
        allowMuting: true,
        customControls: CinemaControls(
          title: () => widget.content.title,
          subtitle: () => widget.content.isSeriesLike
              ? 'Episódio ${widget.episode + 1} · demonstração'
              : 'Vídeo sintético · 90 segundos',
          onClose: () => unawaited(_close()),
          onCast: null,
          onOptions: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Esta edição reproduz um MP4 local de 90 segundos. Qualidades de streaming, Cast e legendas não estão incluídos.\n\nUse os controles para pausar, avançar ou alterar a velocidade.',
              ),
            ),
          ),
        ),
      );
      video.addListener(_observe);
      setState(() => _failed = false);
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _failed = true);
    }
  }

  void _observe() {
    final video = _video;
    if (video == null || !video.value.isInitialized) return;
    if (video.value.hasError && !_failed && mounted) {
      setState(() => _failed = true);
    }
    final position = video.value.position.inSeconds;
    if (video.value.isPlaying || (position - _baselinePosition).abs() >= 1) {
      _interacted = true;
    }
    if (!_interacted) return;
    if ((position - _lastSaved).abs() >= 2) {
      _lastSaved = position;
      unawaited(
        widget.library.savePosition(
          widget.content.id,
          widget.episode,
          position,
        ),
      );
    }
  }

  Future<void> _save() async {
    final video = _video;
    if (_interacted && video != null && video.value.isInitialized) {
      await widget.library.savePosition(
        widget.content.id,
        widget.episode,
        video.value.position.inSeconds,
      );
    }
  }

  Future<void> _close() async {
    await _video?.pause();
    await _save();
    if (mounted) Navigator.pop(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(_video?.pause());
      unawaited(_save());
    }
  }

  Future<void> _retry() async {
    await _save();
    final old = _video;
    old?.removeListener(_observe);
    _chewie?.dispose();
    _chewie = null;
    _video = null;
    await old?.dispose();
    if (!mounted) return;
    setState(() => _failed = false);
    await _initialize();
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _video?.removeListener(_observe);
    unawaited(_save());
    _chewie?.dispose();
    unawaited(_video?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) unawaited(_save());
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Player de demonstração'),
        leading: IconButton(
          tooltip: 'Voltar',
          onPressed: () => unawaited(_close()),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _failed
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Não foi possível reproduzir a mídia local.',
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _retry,
                            child: const Text('Tentar novamente'),
                          ),
                        ],
                      )
                    : _chewie == null
                    ? const CircularProgressIndicator()
                    : Chewie(controller: _chewie!),
              ),
            ),
            ListenableBuilder(
              listenable: widget.library,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  widget.library.error ??
                      'Vídeo sintético local • progresso salvo neste aparelho',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
