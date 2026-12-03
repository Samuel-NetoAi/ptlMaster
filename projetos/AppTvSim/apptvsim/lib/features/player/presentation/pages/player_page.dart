import '../widgets/fullscreen_orientation_policy.dart';
import 'dart:async';
import 'dart:io';
import '../../../../app/services/offline/offline_downloads.dart';
import '../../../../app/services/session_service.dart';
import '../../../../app/services/failure_diagnostics.dart';
import '../../../canais/data/canal_store.dart';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_chrome_cast/enums.dart';
import 'package:video_player/video_player.dart';

import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/services/app_orientation_service.dart';
import 'package:apptvsim/app/services/cast_service.dart';
import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/widgets/error_state_view.dart';

import '../../../account/data/user_settings_repository.dart';
import '../../../home/data/catalog_repository.dart';
import '../../../home/data/models/content_detail.dart';
import '../widgets/cinema_controls.dart';
import '../../data/player_repository.dart';
import '../../data/models/playback_models.dart';

class PlayerRouteArgs {
  const PlayerRouteArgs({required this.contentTitle, this.episodeTitle});

  final String contentTitle;
  final String? episodeTitle;
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    required this.contentId,
    this.episodeId,
    this.routeArgs,
    super.key,
  });

  static const routeName = '/player';

  final String contentId;
  final String? episodeId;
  final PlayerRouteArgs? routeArgs;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  late final int _playbackSessionRevision;
  String? _progressPlaybackId;
  bool _progressPlaybackStarted = false;
  bool _progressWarningShown = false;
  StreamSubscription<void>? _progressNoticeSub;
  late final String? _playbackCanalId;

  // Escada real do Player TV Sim: não há variante 360p (verificado em 17/11).
  static const _qualities = ['auto', '1080p', '720p', '480p'];

  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  PlaybackProgress _progress = const PlaybackProgress.empty();
  String _selectedQuality = 'auto';
  bool _autoplayEnabled = true;
  bool _loading = true;
  bool _reloadingSource = false;
  Duration? _recoveryPosition;
  Duration _lastVideoPosition = Duration.zero;
  Duration _lastVideoDuration = Duration.zero;
  TransitionRoute<dynamic>? _fullscreenRoute;

  Duration get _localPosition => _videoController?.value.hasError == true
      ? _lastVideoPosition
      : (_videoController?.value.position ?? _lastVideoPosition);
  String? _errorMessage;
  int _lastSavedSecond = 0;
  bool _completedSent = false;
  bool _wasPlaying = false;
  bool _hasPlaybackActivity = false;
  bool _orientationSyncScheduled = false;
  final _fullscreenOrientation = FullscreenOrientationPolicy();
  ContentDetail? _contentDetail;
  late String? _currentEpisodeId = widget.episodeId;
  late String? _activeSourceEpisodeId = widget.episodeId;
  late String? _currentEpisodeTitle = widget.routeArgs?.episodeTitle;
  String? _switchingEpisodeId;
  bool _loadingEpisodeCatalog = false;
  bool _episodeCatalogFailed = false;
  Future<void>? _episodeCatalogRequest;
  String? _autoAdvanceEpisodeId;

  // Cast (transmitir para TV) — ver CastService. `_currentSource` guarda a
  // última fonte resolvida pra poder mandar pro Cast sem esperar o usuário
  // trocar de qualidade primeiro.
  PlaybackSource? _currentSource;
  StreamSubscription<GoogleCastSession?>? _castSessionSub;
  StreamSubscription<GoggleCastMediaStatus?>? _castStatusSub;
  GoogleCastSession? _castSession;
  GoggleCastMediaStatus? _castMediaStatus;
  Duration? _pendingCastStartPosition;

  bool get _isCasting =>
      _castSession?.connectionState == GoogleCastConnectState.connected;

  String get _displayTitle =>
      widget.routeArgs?.contentTitle ?? _contentDetail?.title ?? 'Reprodução';

  @override
  void initState() {
    super.initState();
    _playbackSessionRevision = SessionService.instance.revision;
    _playbackCanalId = CanalStore.instance.current?.id;
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      AppOrientationService.enableVideoRotation().then((_) {
        if (mounted) _scheduleOrientationSync();
      }),
    );
    if (_currentEpisodeId != null) unawaited(_loadEpisodeCatalog());
    _progressNoticeSub = PlayerRepository.instance.progressChanges.listen(
      (_) => unawaited(_checkProgressWarning()),
    );
    unawaited(_bootstrap());
    _castSessionSub = CastService.sessionStream.listen(
      _handleCastSessionChange,
    );
  }

  @override
  void dispose() {
    unawaited(_progressNoticeSub?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    unawaited(AppOrientationService.lockPortrait());
    unawaited(_persistProgress(forceComplete: false));
    _videoController?.removeListener(_handleVideoTick);
    _chewieController?.dispose();
    _videoController?.dispose();
    unawaited(_castSessionSub?.cancel());
    unawaited(_castStatusSub?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_persistProgress(forceComplete: false));
    }
  }

  @override
  void didChangeMetrics() {
    _scheduleOrientationSync();
  }

  void _scheduleOrientationSync() {
    if (_orientationSyncScheduled) return;
    _orientationSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _orientationSyncScheduled = false;
      if (!mounted) return;
      _syncFullScreenWithOrientation();
    });
  }

  void _syncFullScreenWithOrientation() {
    final chewie = _chewieController;
    final physicalSize = View.of(context).physicalSize;
    final isLandscape = physicalSize.width > physicalSize.height;

    if (chewie == null) return;
    switch (_fullscreenOrientation.update(landscape: isLandscape)) {
      case FullscreenOrientationAction.enter:
        if (!chewie.isFullScreen) chewie.enterFullScreen();
      case FullscreenOrientationAction.exit:
        if (chewie.isFullScreen) chewie.exitFullScreen();
      case FullscreenOrientationAction.none:
        break;
    }
  }

  Future<void> _checkProgressWarning() async {
    if (_progressWarningShown || _progressPlaybackId == null || !mounted) {
      return;
    }
    final blocked = await PlayerRepository.instance.isProgressBlocked(
      widget.contentId,
      _progressPlaybackId,
      canalId: _playbackCanalId,
    );
    if (!blocked || !mounted || _progressWarningShown) return;
    _progressWarningShown = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'O progresso não está sendo sincronizado. Volte ao título e abra uma nova reprodução para tentar novamente.',
        ),
      ),
    );
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      await _loadUserDefaults();
      if (!_progressPlaybackStarted) {
        _progressPlaybackStarted = true;
        _progressPlaybackId = await PlayerRepository.instance
            .beginExplicitPlayback(widget.contentId, canalId: _playbackCanalId);
      }
      try {
        _progress = await PlayerRepository.instance.getProgress(
          widget.contentId,
          episodeId: _currentEpisodeId,
          playbackId: _progressPlaybackId,
        );
      } catch (_) {
        // Sem rede e sem posição salva: um download completo ainda pode
        // tocar (do início). Online, a falha segue para o retry (item 3.3).
        final local = await OfflineDownloads.instance
            .localPlaylistPath(widget.contentId, _currentEpisodeId)
            .catchError((_) => null);
        if (local == null) rethrow;
        _progress = const PlaybackProgress.empty();
      }
      unawaited(_checkProgressWarning());
      if (_progress.episodeId != _currentEpisodeId || _progress.completed) {
        _progress = const PlaybackProgress.empty();
      }
      _lastSavedSecond = _progress.resumePositionSeconds;
      await _loadSource(
        episodeId: _currentEpisodeId,
        quality: _selectedQuality,
        startAt: Duration(seconds: _progress.resumePositionSeconds),
        autoPlay: _autoplayEnabled,
      );
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = error is PlaybackUnavailableException
            ? error.message
            : 'Não foi possível iniciar a reprodução.';
      });
    }
  }

  Future<void> _retryPlayback() async {
    if (_reloadingSource ||
        !mounted ||
        !SessionService.instance.isCurrent(_playbackSessionRevision)) {
      return;
    }
    if (_currentSource == null) {
      await _bootstrap();
      return;
    }
    final position = _recoveryPosition ?? _localPosition;
    _recoveryPosition = position;
    setState(() => _reloadingSource = true);
    try {
      await _loadSource(
        episodeId: _activeSourceEpisodeId,
        quality: _selectedQuality,
        startAt: position,
        autoPlay: true,
      );
      _recoveryPosition = null;
      if (mounted) setState(() => _errorMessage = null);
    } catch (error) {
      FailureDiagnostics.instance.record(
        FailureArea.player,
        FailureOperation.recoverPlayer,
        error,
      );
      if (mounted) {
        setState(
          () => _errorMessage = error is PlaybackUnavailableException
              ? error.message
              : 'Não foi possível retomar a reprodução.',
        );
      }
    } finally {
      if (mounted) setState(() => _reloadingSource = false);
    }
  }

  Future<void> _loadEpisodeCatalog() =>
      _episodeCatalogRequest ??= _fetchEpisodeCatalog().whenComplete(() {
        _episodeCatalogRequest = null;
      });

  Future<void> _fetchEpisodeCatalog() async {
    if (_currentEpisodeId == null) return;
    setState(() {
      _loadingEpisodeCatalog = true;
      _episodeCatalogFailed = false;
    });

    try {
      final content = await CatalogRepository.instance.getContentDetail(
        widget.contentId,
      );
      if (!mounted) return;
      final currentEpisode = content.episodeById(_currentEpisodeId!);
      setState(() {
        _contentDetail = content;
        _currentEpisodeTitle = currentEpisode == null
            ? _currentEpisodeTitle
            : '${currentEpisode.label} • ${currentEpisode.title}';
        _loadingEpisodeCatalog = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingEpisodeCatalog = false;
        _episodeCatalogFailed = true;
      });
    }
  }

  Future<void> _loadUserDefaults() async {
    try {
      final profile = await UserSettingsRepository.instance.getProfile();
      _selectedQuality = _normalizeQuality(profile.defaultQuality);
      _autoplayEnabled = profile.autoplayEnabled;
    } catch (_) {
      _selectedQuality = 'auto';
      _autoplayEnabled = true;
    }
  }

  Future<void> _loadSource({
    required String? episodeId,
    required String quality,
    required Duration startAt,
    required bool autoPlay,
  }) async {
    // Download completo tem prioridade: toca sem rede e sem gastar dados.
    final localPath = await OfflineDownloads.instance
        .localPlaylistPath(widget.contentId, episodeId)
        .catchError((_) => null);
    final source = localPath != null
        ? PlaybackSource.local(localPath)
        : await PlayerRepository.instance.getPlaybackSource(
            widget.contentId,
            episodeId: episodeId,
            quality: quality,
          );
    if (!mounted) throw StateError('Player fechado.');
    final previousSource = _currentSource;
    final previousEpisodeId = _activeSourceEpisodeId;
    final previousPosition = _localPosition;
    final previousPlaying = _videoController?.value.isPlaying ?? false;
    final fullscreen = _chewieController?.isFullScreen ?? false;
    final previousVideo = _videoController;
    final previousChewie = _chewieController;
    if (fullscreen) {
      final route = _fullscreenRoute;
      previousChewie?.exitFullScreen();
      // A rota ainda usa os controles durante a animação de saída.
      if (route != null) await route.completed;
    }
    if (!mounted) throw StateError('Player fechado.');
    previousVideo?.removeListener(_handleVideoTick);
    _videoController = null;
    _chewieController = null;
    setState(() {});
    // Desmontar Chewie e seus listeners antes de liberar os controllers.
    await WidgetsBinding.instance.endOfFrame;
    previousChewie?.dispose();
    await previousVideo?.dispose();
    try {
      await _openSource(
        source: source,
        episodeId: episodeId,
        startAt: startAt,
        autoPlay: autoPlay,
        restoreFullScreen: fullscreen,
      );
    } catch (_) {
      if (mounted && previousSource != null) {
        try {
          await _openSource(
            source: previousSource,
            episodeId: previousEpisodeId,
            startAt: previousPosition,
            autoPlay: previousPlaying,
            restoreFullScreen: fullscreen,
          );
        } catch (_) {
          if (mounted) {
            setState(
              () => _errorMessage = 'Não foi possível retomar a reprodução.',
            );
          }
        }
      }
      rethrow;
    }
  }

  Future<void> _openSource({
    required PlaybackSource source,
    required String? episodeId,
    required Duration startAt,
    required bool autoPlay,
    required bool restoreFullScreen,
  }) async {
    final options = VideoPlayerOptions(
      mixWithOthers: true,
      allowBackgroundPlayback: false,
    );
    final controller = source.isLocal
        ? VideoPlayerController.file(
            File(source.localFilePath!),
            videoPlayerOptions: options,
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(source.streamUrl),
            httpHeaders: ApiConfig.videoRequestHeaders,
            videoPlayerOptions: options,
          );

    try {
      await controller.initialize();
      if (!mounted) {
        throw StateError('Player fechado antes de a fonte ficar pronta.');
      }
      if (startAt > Duration.zero) {
        await controller.seekTo(
          startAt > controller.value.duration
              ? controller.value.duration
              : startAt,
        );
      }
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
    if (!mounted) {
      await controller.dispose();
      throw StateError('Player fechado antes de a fonte ficar pronta.');
    }
    _lastVideoPosition = controller.value.position;
    _lastVideoDuration = controller.value.duration;
    controller.addListener(_handleVideoTick);

    final chewie = ChewieController(
      videoPlayerController: controller,
      autoPlay: autoPlay,
      looping: false,
      allowMuting: false,
      allowFullScreen: true,
      allowPlaybackSpeedChanging: true,
      // The fullscreen button forces landscape, even when held upright.
      // Leaving fullscreen restores normal video rotation.
      deviceOrientationsOnEnterFullScreen:
          AppOrientationService.fullscreenLandscape,
      deviceOrientationsAfterFullScreen: AppOrientationService.videoPlayback,
      showControlsOnInitialize: true,
      routePageBuilder: (context, animation, secondaryAnimation, provider) {
        _fullscreenRoute = ModalRoute.of(context) as TransitionRoute<dynamic>?;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          body: Container(
            alignment: Alignment.center,
            color: Colors.black,
            child: provider,
          ),
        );
      },
      customControls: CinemaControls(
        title: () => _displayTitle,
        subtitle: () => _currentEpisodeTitle,
        onClose: _closePlayer,
        onOptions: _showQualitySelector,
        onCast: CastService.enabled ? _showCastSheet : null,
        onEpisodes: widget.episodeId == null ? null : _showEpisodes,
      ),
      materialProgressColors: ChewieProgressColors(
        playedColor: AppChromeColors.watchedProgress,
        handleColor: AppChromeColors.watchedProgress,
        backgroundColor: AppChromeColors.watchedProgressTrack,
        bufferedColor: const Color(0xFF929292),
      ),
      additionalOptions: (context) => [
        OptionItem(
          onTap: (_) => _showQualitySelector(),
          iconData: Icons.high_quality_rounded,
          title: 'Qualidade (${_selectedQuality.toUpperCase()})',
        ),
      ],
      errorBuilder: (context, message) => ErrorStateView(
        message: 'A reprodução foi interrompida. Tente novamente.',
        onRetry: _reloadingSource ? null : _retryPlayback,
      ),
    );

    final previousVideo = _videoController;
    final previousChewie = _chewieController;

    final wasFullScreen =
        restoreFullScreen || (previousChewie?.isFullScreen ?? false);
    if (previousChewie?.isFullScreen ?? false) previousChewie!.exitFullScreen();
    _videoController = controller;
    _chewieController = chewie;
    _currentSource = source;
    _activeSourceEpisodeId = episodeId;
    _hasPlaybackActivity = startAt > Duration.zero;
    _wasPlaying = false;
    _scheduleOrientationSync();

    if (wasFullScreen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _chewieController == chewie && !chewie.isFullScreen) {
          chewie.enterFullScreen();
        }
      });
    }
    previousVideo?.removeListener(_handleVideoTick);
    previousChewie?.dispose();
    previousVideo?.dispose();
  }

  Future<void> _showQualitySelector() async {
    if (_reloadingSource || _switchingEpisodeId != null) return;
    if (_currentSource?.isLocal == true) {
      final quality = OfflineDownloads.instance
          .find(widget.contentId, _activeSourceEpisodeId)
          ?.quality;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Reproduzindo o download${quality == null ? '' : ' em ${quality.toUpperCase()}'}. '
              'Para trocar a qualidade, remova e baixe de novo.',
            ),
          ),
        );
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              const Text(
                'Qualidade de reprodução',
                style: TextStyle(
                  color: Color(0xFF171717),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              for (final quality in _qualities)
                ListTile(
                  leading: Icon(
                    quality == _selectedQuality
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: quality == _selectedQuality
                        ? const Color(0xFF00875A)
                        : const Color(0xFF626262),
                  ),
                  title: Text(
                    quality == 'auto' ? 'Automática' : quality.toUpperCase(),
                    style: const TextStyle(color: Color(0xFF171717)),
                  ),
                  onTap: () => Navigator.of(context).pop(quality),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || selected == null || selected == _selectedQuality) return;

    final previousQuality = _selectedQuality;
    final previousPosition = _localPosition;
    final wasPlaying = _videoController?.value.isPlaying ?? false;

    setState(() => _reloadingSource = true);
    _selectedQuality = selected;
    try {
      if (_isCasting) {
        await _switchCastSource(quality: selected);
      } else {
        await _loadSource(
          episodeId: _currentEpisodeId,
          quality: selected,
          startAt: previousPosition,
          autoPlay: wasPlaying,
        );
      }
    } catch (_) {
      // Mantém a fonte anterior tocando; só a troca de qualidade falhou.
      _selectedQuality = previousQuality;
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Não foi possível trocar a qualidade. Tente novamente.',
              ),
            ),
          );
      }
    }
    if (!mounted) return;
    setState(() => _reloadingSource = false);
  }

  void _handleVideoTick() {
    final controller = _videoController;
    if (controller == null ||
        controller.value.hasError ||
        !controller.value.isInitialized) {
      return;
    }
    _lastVideoPosition = controller.value.position;
    _lastVideoDuration = controller.value.duration;
    if (_isCasting) return;

    _evaluateProgress(
      positionSeconds: controller.value.position.inSeconds,
      durationSeconds: controller.value.duration.inSeconds,
      isPlaying: controller.value.isPlaying,
    );
    if (controller.value.isCompleted) {
      unawaited(_advanceAfterCompletion());
    } else if (controller.value.position <
        controller.value.duration - const Duration(seconds: 3)) {
      _autoAdvanceEpisodeId = null;
    }
  }

  Future<void> _advanceAfterCompletion() async {
    final episodeId = _currentEpisodeId;
    if (!_autoplayEnabled ||
        episodeId == null ||
        _isCasting ||
        _reloadingSource ||
        _switchingEpisodeId != null ||
        _autoAdvanceEpisodeId == episodeId ||
        !SessionService.instance.isCurrent(_playbackSessionRevision)) {
      return;
    }
    _autoAdvanceEpisodeId = episodeId;
    if (_contentDetail == null) await _loadEpisodeCatalog();
    if (!mounted ||
        episodeId != _currentEpisodeId ||
        !SessionService.instance.isCurrent(_playbackSessionRevision)) {
      return;
    }
    final next =
        _contentDetail?.episodesAfter(episodeId) ?? const <ContentEpisode>[];
    if (next.isEmpty) return;
    await _playEpisode(next.first, fromBeginning: true, automatic: true);
  }

  void _handleCastStatusTick(GoggleCastMediaStatus? status) {
    if (!mounted) return;
    setState(() => _castMediaStatus = status);
    if (status == null) return;

    _evaluateProgress(
      positionSeconds: CastService.playerPosition.inSeconds,
      durationSeconds: status.mediaInformation?.duration?.inSeconds ?? 0,
      isPlaying: status.playerState == CastMediaPlayerState.playing,
    );
  }

  /// Compartilhado por `_handleVideoTick` e `_handleCastStatusTick`: ambos
  /// reduzem a posição/estado de reprodução (local ou remota, via Cast) à
  /// mesma decisão de quando persistir progresso.
  void _evaluateProgress({
    required int positionSeconds,
    required int durationSeconds,
    required bool isPlaying,
  }) {
    final paused = _wasPlaying && !isPlaying;
    _wasPlaying = isPlaying;
    if (positionSeconds > 0 || isPlaying) _hasPlaybackActivity = true;
    if (durationSeconds <= 0) return;
    if (positionSeconds < durationSeconds - 3) _completedSent = false;

    final hasCompleted =
        durationSeconds > 0 && positionSeconds >= (durationSeconds - 3);
    if (hasCompleted && !_completedSent) {
      _completedSent = true;
      unawaited(_persistProgress(forceComplete: true));
      return;
    }

    if (paused ||
        (isPlaying && (positionSeconds - _lastSavedSecond).abs() >= 10)) {
      _lastSavedSecond = positionSeconds;
      unawaited(_persistProgress(forceComplete: false));
    }
  }

  Future<void> _persistProgress({required bool forceComplete}) async {
    final int position;
    final int duration;

    if (_isCasting) {
      position = CastService.playerPosition.inSeconds;
      duration = _castMediaStatus?.mediaInformation?.duration?.inSeconds ?? 0;
    } else {
      final controller = _videoController;
      if (controller == null) return;
      position = _localPosition.inSeconds;
      duration =
          (controller.value.hasError
                  ? _lastVideoDuration
                  : controller.value.duration)
              .inSeconds;
    }

    if (duration <= 0 || !_hasPlaybackActivity) return;
    final completed =
        forceComplete || (duration > 0 && position >= duration - 3);

    await PlayerRepository.instance.saveProgress(
      contentId: widget.contentId,
      contentTitle: _displayTitle,
      thumbnailUrl: _contentDetail?.thumbnailUrl,
      sessionRevision: _playbackSessionRevision,
      playbackId: _progressPlaybackId,
      canalId: _playbackCanalId,
      episodeId: _activeSourceEpisodeId,
      durationSeconds: duration,
      positionSeconds: position,
      completed: completed,
    );
  }

  /// Chamado a cada mudança de `CastService.sessionStream`. Cuida das duas
  /// transições que importam pro player: sessão acabou de conectar (manda a
  /// fonte atual pra TV, retomando de onde a reprodução local estava) e
  /// sessão acabou de cair (retoma a reprodução local a partir da última
  /// posição reportada pela TV).
  void _handleCastSessionChange(GoogleCastSession? session) {
    if (!mounted) return;

    final wasConnected = _isCasting;
    final isConnected =
        session?.connectionState == GoogleCastConnectState.connected;
    setState(() => _castSession = session);

    if (isConnected && !wasConnected) {
      _castStatusSub ??= CastService.mediaStatusStream.listen(
        _handleCastStatusTick,
      );
      unawaited(_beginCastPlayback());
    } else if (!isConnected && wasConnected) {
      final resumeAt = CastService.playerPosition;
      unawaited(_castStatusSub?.cancel());
      _castStatusSub = null;
      setState(() => _castMediaStatus = null);
      unawaited(_resumeLocalPlayback(resumeAt));
    }
  }

  Future<void> _beginCastPlayback() async {
    final source = _currentSource;
    if (source == null) return;

    _videoController?.pause();
    final startAt =
        _pendingCastStartPosition ??
        _videoController?.value.position ??
        Duration.zero;
    _pendingCastStartPosition = null;

    try {
      await CastService.loadMedia(
        contentId: widget.contentId,
        streamUrl: Uri.parse(source.streamUrl),
        title: _displayTitle,
        subtitle: _currentEpisodeTitle,
        duration: _videoController?.value.duration,
        startPosition: startAt,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Não foi possível iniciar a transmissão para a TV.',
              ),
            ),
          );
      }
    }
  }

  /// Troca a fonte carregada no dispositivo de Cast (qualidade, modo de
  /// movimento ou episódio) sem recriar o player local, que segue pausado
  /// enquanto a sessão de cast estiver ativa.
  Future<void> _switchCastSource({
    required String quality,
    String? episodeId,
    Duration? startPosition,
  }) async {
    final targetEpisodeId = episodeId ?? _currentEpisodeId;
    final source = await PlayerRepository.instance.getPlaybackSource(
      widget.contentId,
      episodeId: targetEpisodeId,
      quality: quality,
    );

    _currentSource = source;
    _activeSourceEpisodeId = targetEpisodeId;

    await CastService.loadMedia(
      contentId: widget.contentId,
      streamUrl: Uri.parse(source.streamUrl),
      title: _displayTitle,
      subtitle: _currentEpisodeTitle,
      startPosition: startPosition ?? CastService.playerPosition,
    );
  }

  Future<void> _resumeLocalPlayback(Duration resumeAt) async {
    if (!mounted) return;
    setState(() => _reloadingSource = true);
    try {
      await _loadSource(
        episodeId: _currentEpisodeId,
        quality: _selectedQuality,
        startAt: resumeAt,
        autoPlay: true,
      );
    } catch (_) {
      _recoveryPosition = resumeAt;
      if (mounted) {
        setState(
          () => _errorMessage = 'Não foi possível retomar a reprodução.',
        );
      }
    }
    if (!mounted) return;
    setState(() => _reloadingSource = false);
  }

  void _toggleCastPlayPause() {
    final playing =
        _castMediaStatus?.playerState == CastMediaPlayerState.playing;
    unawaited(playing ? CastService.pause() : CastService.play());
  }

  Future<void> _connectToCastDevice(GoogleCastDevice device) async {
    _pendingCastStartPosition =
        _videoController?.value.position ?? Duration.zero;
    try {
      await CastService.connect(device);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Não foi possível conectar a esse dispositivo.'),
            ),
          );
      }
    }
  }

  Future<void> _showCastSheet() async {
    if (_isCasting) {
      await _showConnectedCastSheet();
      return;
    }

    CastService.startDiscovery();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141414),
      builder: (context) => SafeArea(
        child: StreamBuilder<List<GoogleCastDevice>>(
          stream: CastService.devicesStream,
          initialData: const [],
          builder: (context, snapshot) {
            final devices = snapshot.data ?? const [];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                const Text(
                  'Transmitir para',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                if (devices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Procurando TVs compatíveis na mesma rede Wi-Fi…',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final device in devices)
                    ListTile(
                      leading: const Icon(
                        Icons.tv_rounded,
                        color: Colors.white70,
                      ),
                      title: Text(
                        device.friendlyName,
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: device.modelName == null
                          ? null
                          : Text(
                              device.modelName!,
                              style: const TextStyle(color: Colors.white54),
                            ),
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(_connectToCastDevice(device));
                      },
                    ),
                const SizedBox(height: 12),
              ],
            );
          },
        ),
      ),
    );
    CastService.stopDiscovery();
  }

  Future<void> _showConnectedCastSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141414),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const Icon(
              Icons.cast_connected_rounded,
              color: Color(0xFF17C984),
              size: 32,
            ),
            const SizedBox(height: 10),
            Text(
              'Transmitindo para ${CastService.connectedDeviceName ?? "TV"}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.cast_rounded, color: Colors.redAccent),
              title: const Text(
                'Parar transmissão',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(CastService.disconnect());
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _playEpisode(
    ContentEpisode episode, {
    bool fromBeginning = false,
    bool automatic = false,
  }) async {
    if (_reloadingSource ||
        _switchingEpisodeId != null ||
        episode.id == _currentEpisodeId) {
      return;
    }

    final previousController = _videoController;
    final wasPlaying = previousController?.value.isPlaying ?? false;
    final wasCasting = _isCasting;
    final previousTitle = _currentEpisodeTitle;
    setState(() {
      _switchingEpisodeId = episode.id;
      _reloadingSource = true;
    });

    try {
      await _persistProgress(forceComplete: false);
      if (!wasCasting) await previousController?.pause();
      if (!mounted) return;
      final playbackId = automatic
          ? _progressPlaybackId
          : await PlayerRepository.instance.beginExplicitPlayback(
              widget.contentId,
              canalId: _playbackCanalId,
            );
      var nextProgress = fromBeginning
          ? const PlaybackProgress.empty()
          : await PlayerRepository.instance.getProgress(
              widget.contentId,
              episodeId: episode.id,
              playbackId: automatic ? null : playbackId,
            );
      if (nextProgress.episodeId != episode.id || nextProgress.completed) {
        nextProgress = const PlaybackProgress.empty();
      }

      _currentEpisodeTitle = '${episode.label} • ${episode.title}';
      if (wasCasting) {
        await _switchCastSource(
          quality: _selectedQuality,
          episodeId: episode.id,
          startPosition: Duration(seconds: nextProgress.resumePositionSeconds),
        );
      } else {
        await _loadSource(
          episodeId: episode.id,
          quality: _selectedQuality,
          startAt: Duration(seconds: nextProgress.resumePositionSeconds),
          autoPlay: true,
        );
      }
      if (!mounted) return;
      _progressPlaybackId = playbackId;
      if (!automatic) _progressWarningShown = false;
      unawaited(_checkProgressWarning());
      setState(() {
        _currentEpisodeId = episode.id;
        _progress = nextProgress;
        _lastSavedSecond = nextProgress.resumePositionSeconds;
        _completedSent = false;
      });
    } catch (error) {
      _currentEpisodeTitle = previousTitle;
      if (mounted && wasPlaying && !wasCasting) await _videoController?.play();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                error is PlaybackUnavailableException
                    ? error.message
                    : 'Não foi possível abrir este episódio. Tente novamente.',
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _switchingEpisodeId = null;
          _reloadingSource = false;
        });
      }
    }
  }

  String _normalizeQuality(String quality) {
    if (_qualities.contains(quality)) return quality;
    return 'auto';
  }

  void _closePlayer() {
    final chewie = _chewieController;
    if (chewie != null && chewie.isFullScreen) chewie.exitFullScreen();
    Navigator.of(context).pop();
  }

  Future<void> _showEpisodes() async {
    final episode = await showModalBottomSheet<ContentEpisode>(
      context: context,
      backgroundColor: const Color(0xFF141414),
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: StatefulBuilder(
            builder: (context, updateSheet) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _UpcomingEpisodesSection(
                content: _contentDetail,
                episodes:
                    _contentDetail?.episodesAfter(_currentEpisodeId!) ??
                    const [],
                loading: _loadingEpisodeCatalog,
                failed: _episodeCatalogFailed,
                switchingEpisodeId: _switchingEpisodeId,
                onRetry: () async {
                  final future = _loadEpisodeCatalog();
                  updateSheet(() {});
                  await future;
                  if (context.mounted) updateSheet(() {});
                },
                onEpisodeTap: (episode) => Navigator.of(context).pop(episode),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && episode != null) await _playEpisode(episode);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
            : _errorMessage != null
            ? Stack(
                children: [
                  Center(
                    child: ErrorStateView(
                      message: _errorMessage!,
                      messageStyle: const TextStyle(color: Colors.white),
                      padding: const EdgeInsets.all(24),
                      filled: true,
                      onRetry: _reloadingSource ? null : _retryPlayback,
                    ),
                  ),
                  IconButton(
                    onPressed: _closePlayer,
                    tooltip: 'Fechar vídeo',
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              )
            : Stack(
                children: [
                  Positioned.fill(
                    child: Center(
                      child: _isCasting
                          ? _CastingPanel(
                              deviceName:
                                  CastService.connectedDeviceName ?? 'TV',
                              title: _displayTitle,
                              status: _castMediaStatus,
                              onPlayPause: _toggleCastPlayPause,
                            )
                          : SizedBox.expand(
                              child: _chewieController == null
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : Chewie(controller: _chewieController!),
                            ),
                    ),
                  ),
                  if (_isCasting)
                    Row(
                      children: [
                        IconButton(
                          onPressed: _closePlayer,
                          tooltip: 'Fechar vídeo',
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: _showCastSheet,
                          tooltip: 'Transmitindo para a TV',
                          icon: const Icon(
                            Icons.cast_connected,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  if (_reloadingSource)
                    const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Substitui a área de vídeo enquanto uma sessão de cast está ativa — o
/// player local fica pausado e escondido, e os controles aqui passam a
/// comandar a reprodução remota via [CastService].
class _CastingPanel extends StatelessWidget {
  const _CastingPanel({
    required this.deviceName,
    required this.title,
    required this.status,
    required this.onPlayPause,
  });

  final String deviceName;
  final String title;
  final GoggleCastMediaStatus? status;
  final VoidCallback onPlayPause;

  @override
  Widget build(BuildContext context) {
    final isPlaying = status?.playerState == CastMediaPlayerState.playing;
    final position = CastService.playerPosition;
    final duration = status?.mediaInformation?.duration ?? Duration.zero;
    final progress = duration.inMilliseconds > 0
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: const Color(0xFF0B0B0B),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cast_connected_rounded,
                color: Color(0xFF17C984),
                size: 46,
              ),
              const SizedBox(height: 10),
              Text(
                'Transmitindo para $deviceName',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 160,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: Colors.white24,
                  color: const Color(0xFF17C984),
                ),
              ),
              const SizedBox(height: 6),
              IconButton(
                onPressed: onPlayPause,
                icon: Icon(
                  isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingEpisodesSection extends StatelessWidget {
  const _UpcomingEpisodesSection({
    required this.content,
    required this.episodes,
    required this.loading,
    required this.failed,
    required this.switchingEpisodeId,
    required this.onRetry,
    required this.onEpisodeTap,
  });

  final ContentDetail? content;
  final List<ContentEpisode> episodes;
  final bool loading;
  final bool failed;
  final String? switchingEpisodeId;
  final VoidCallback onRetry;
  final ValueChanged<ContentEpisode> onEpisodeTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Próximos episódios',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Continue assistindo sem precisar voltar para a série.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.58),
            fontSize: 13,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        if (loading)
          const _UpcomingEpisodesLoading()
        else if (failed)
          _UpcomingEpisodesError(onRetry: onRetry)
        else if (episodes.isEmpty)
          const _LastEpisodeMessage()
        else
          for (final episode in episodes)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _UpcomingEpisodeCard(
                episode: episode,
                seasonTitle:
                    content?.seasonForEpisode(episode.id)?.title ?? 'Temporada',
                loading: switchingEpisodeId == episode.id,
                enabled: switchingEpisodeId == null,
                onTap: () => onEpisodeTap(episode),
              ),
            ),
      ],
    );
  }
}

class _UpcomingEpisodeCard extends StatelessWidget {
  const _UpcomingEpisodeCard({
    required this.episode,
    required this.seasonTitle,
    required this.loading,
    required this.enabled,
    required this.onTap,
  });

  final ContentEpisode episode;
  final String seasonTitle;
  final bool loading;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Assistir ${episode.label}, ${episode.title}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.055),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: _EpisodeArtwork(
                    url: episode.thumbnailUrl,
                    title: episode.title,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${episode.label} • ${episode.title}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$seasonTitle • ${episode.durationMinutes} min',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (loading)
                  const SizedBox.square(
                    dimension: 27,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                else
                  const Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeArtwork extends StatelessWidget {
  const _EpisodeArtwork({required this.url, required this.title});

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Container(
      width: 104,
      height: 60,
      color: const Color(0xFF1D1D1D),
      alignment: Alignment.center,
      child: const Icon(Icons.movie_outlined, color: Colors.white38, size: 25),
    );

    if (url.isEmpty) return fallback();
    return Image.network(
      url,
      width: 104,
      height: 60,
      fit: BoxFit.cover,
      semanticLabel: title,
      errorBuilder: (_, _, _) => fallback(),
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Container(
              width: 104,
              height: 60,
              color: const Color(0xFF1D1D1D),
              alignment: Alignment.center,
              child: const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
    );
  }
}

class _UpcomingEpisodesLoading extends StatelessWidget {
  const _UpcomingEpisodesLoading();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: const SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

class _UpcomingEpisodesError extends StatelessWidget {
  const _UpcomingEpisodesError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Não foi possível carregar os próximos episódios.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    );
  }
}

class _LastEpisodeMessage extends StatelessWidget {
  const _LastEpisodeMessage();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline_rounded, color: Colors.white54),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Você chegou ao último episódio disponível.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.68),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
