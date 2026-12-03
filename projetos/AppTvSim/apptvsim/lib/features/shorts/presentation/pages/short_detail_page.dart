import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/widgets/error_state_view.dart';

import '../../../home/presentation/pages/content_detail_page.dart';
import '../../../home/presentation/pages/main_shell_page.dart';
import '../../data/hidden_shorts_storage.dart';
import '../../data/models/short_video.dart';
import '../../data/shorts_audio_preference.dart';
import '../../data/shorts_repository.dart';
import '../providers/short_providers.dart';
import '../../../../app/widgets/center_toast.dart';
import '../widgets/short_page_widgets.dart';
import '../widgets/short_safety_sheet.dart';

/// Página standalone de UM short — aberta por link de compartilhar (App
/// Link/Universal Link) fora do feed vertical de Explorar. Diferente de
/// [ExploreTab] (em `explore_tab.dart`), que pagina uma lista em memória,
/// aqui não existe feed: busca só o item pelo id (`ShortsController::show`
/// no backend) e mostra ele sozinho, sem swipe pro próximo.
class ShortDetailPage extends ConsumerWidget {
  const ShortDetailPage({required this.shortId, super.key});

  static const routeName = '/shorts';

  final String shortId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(shortDetailProvider(shortId));

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          detail.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: Color(0xFF17C984)),
            ),
            error: (_, _) => ErrorStateView.feed(
              message:
                  'Não foi possível carregar este short.\nEle pode ter sido removido.',
              onRetry: () => ref.invalidate(shortDetailProvider(shortId)),
            ),
            data: (short) => _ShortDetailVideo(short: short),
          ),
          // Botão de voltar sempre visível, fora do switch acima de
          // propósito — mesmo motivo do header do ExploreTab (achado
          // crítico da QA TV-110): chrome de navegação não pode depender de
          // haver conteúdo carregado.
          Positioned(
            top: MediaQuery.paddingOf(context).top + 14,
            left: 13,
            child: IconButton(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(MainShellPage.routeName),
              tooltip: 'Voltar',
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.35),
                shape: const CircleBorder(),
              ),
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortDetailVideo extends ConsumerStatefulWidget {
  const _ShortDetailVideo({required this.short});

  final ShortVideo short;

  @override
  ConsumerState<_ShortDetailVideo> createState() => _ShortDetailVideoState();
}

class _ShortDetailVideoState extends ConsumerState<_ShortDetailVideo>
    with SingleTickerProviderStateMixin {
  // Duração mínima assistida (se o short não completar um loop antes disso)
  // para contar como view — mesmo threshold de ExploreTab.
  static const _minWatchTimeForView = Duration(seconds: 3);

  late final AnimationController _motion;
  late ShortVideo _short;
  VideoPlayerController? _controller;
  bool _initializing = true;
  bool _failed = false;
  bool _viewRegistered = false;

  @override
  void initState() {
    super.initState();
    _short = widget.short;
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    unawaited(_initController());
    ShortsAudioPreference.instance.addListener(_applyMuteToController);
    unawaited(
      ShortsAudioPreference.instance.load().then((_) {
        if (mounted) _applyMuteToController();
      }),
    );
  }

  @override
  void dispose() {
    ShortsAudioPreference.instance.removeListener(_applyMuteToController);
    _motion.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _applyMuteToController() {
    final controller = _controller;
    if (controller == null) return;
    unawaited(
      controller.setVolume(ShortsAudioPreference.instance.isMuted ? 0 : 1),
    );
  }

  Future<void> _initController() async {
    final url = _short.videoUrl;
    if (url.isEmpty) {
      setState(() {
        _failed = true;
        _initializing = false;
      });
      return;
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: ApiConfig.videoRequestHeaders,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: false,
      ),
    );

    try {
      await controller.initialize().timeout(const Duration(seconds: 18));
      await controller.setLooping(false);
      await controller.setVolume(
        ShortsAudioPreference.instance.isMuted ? 0 : 1,
      );
      controller.addListener(_handleVideoTick);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
      });
      unawaited(controller.play());
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _failed = true;
        _initializing = false;
      });
    }
  }

  void _handleVideoTick() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    if (!value.isInitialized) return;

    final limit = shortDurationLimit(
      declaredSeconds: _short.durationSeconds,
      nativeDuration: value.duration,
    );
    final completedLoop = limit > Duration.zero && value.position >= limit;
    if (completedLoop) {
      unawaited(controller.seekTo(Duration.zero));
      unawaited(controller.play());
    }

    if (!_viewRegistered &&
        (completedLoop || value.position >= _minWatchTimeForView)) {
      _viewRegistered = true;
      unawaited(ShortsRepository.instance.registerView(_short.id));
    }
  }

  Future<void> _togglePlayback() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  void _toggleVolume() {
    unawaited(ShortsAudioPreference.instance.toggle());
  }

  Future<void> _toggleFavorite() {
    return ref
        .read(shortFavoritesControllerProvider.notifier)
        .toggle(_short.id);
  }

  void _openRelatedContent() {
    final related = _short.relatedContent;
    if (related == null) {
      _showSnack('Este vídeo ainda não tem um conteúdo relacionado.');
      return;
    }
    context.push('${ContentDetailPage.routeName}/${related.id}');
  }

  /// Ocultado por "Não tenho interesse" ou denúncia — com "Desfazer".
  bool _hidden = false;

  Future<bool> _send(Future<void> Function() call) async {
    try {
      await call();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Botão de segurança: mesmas opções do Explorar. Ao ocultar, o vídeo dá
  /// lugar a um aviso (o voltar continua ali) e o "Desfazer" o traz de volta.
  Future<void> _openSafety() async {
    final action = await showShortSafetySheet(context);
    if (!mounted || action == null) return;
    final repository = ShortsRepository.instance;
    switch (action) {
      case ShortSafetyAction.interested:
        unawaited(
          _send(() => repository.setInterest(_short.id, interested: true)),
        );
        _showSnack('Obrigado! Vamos levar isso em conta.');
      case ShortSafetyAction.notInterested:
        final choice = await showNotInterestedSheet(context, _short);
        if (!mounted) return;
        final sending = _send(
          () => repository.setInterest(
            _short.id,
            interested: false,
            reason: choice.reason.code,
            note: choice.note,
          ),
        );
        _hide(
          notInterestedMessage(choice.reason, _short),
          undo: () async {
            await sending;
            await repository.clearInterest(_short.id);
          },
        );
      case ShortSafetyAction.report:
        final reason = await showShortReportReasonSheet(context);
        if (!mounted || reason == null) return;
        final sent = await _send(
          () => repository.reportShort(_short.id, reason.code),
        );
        if (!mounted) return;
        _hide(
          sent
              ? 'Denúncia enviada. Obrigado por ajudar a manter a TV SIM segura.'
              : 'Não foi possível enviar a denúncia agora. O vídeo foi ocultado para você.',
          undo: sent ? () => repository.withdrawReport(_short.id) : null,
        );
    }
  }

  void _hide(String message, {required Future<void> Function()? undo}) {
    final shortId = _short.id;
    _controller?.pause();
    setState(() => _hidden = true);
    unawaited(
      HiddenShortsStorage.instance.hide(shortId).catchError((Object _) {}),
    );
    showCenterToast(
      context,
      message,
      actionLabel: 'Desfazer',
      onAction: () {
        if (undo != null) unawaited(_send(undo));
        unawaited(
          HiddenShortsStorage.instance
              .unhide(shortId)
              .catchError((Object _) {}),
        );
        if (!mounted) return;
        setState(() => _hidden = false);
        _controller?.play();
      },
    );
  }

  /// Avisos do Explorar aparecem no meio da tela.
  void _showSnack(String message) => showCenterToast(context, message);

  @override
  Widget build(BuildContext context) {
    final isFavorite =
        ref
            .watch(shortFavoritesControllerProvider)
            .value
            ?.contains(_short.id) ??
        false;
    if (_hidden) return const _HiddenShortNotice();
    return ListenableBuilder(
      listenable: ShortsAudioPreference.instance,
      builder: (context, _) => ShortPageView(
        short: _short,
        controller: _controller,
        isCurrent: true,
        initializing: _initializing,
        failed: _failed,
        motion: _motion,
        isMuted: ShortsAudioPreference.instance.isMuted,
        isFavorite: isFavorite,
        onTap: _togglePlayback,
        onVolumeTap: _toggleVolume,
        onFavoriteTap: _toggleFavorite,
        onShareTap: () => shareShort(context, _short),
        onPlayTap: _openRelatedContent,
        onMoreTap: _openSafety,
      ),
    );
  }
}

class _HiddenShortNotice extends StatelessWidget {
  const _HiddenShortNotice();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const ValueKey('short-detail-hidden'),
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.visibility_off_outlined,
              color: Colors.white.withValues(alpha: 0.7),
              size: 34,
            ),
            const SizedBox(height: 14),
            const Text(
              'Este vídeo foi ocultado.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
