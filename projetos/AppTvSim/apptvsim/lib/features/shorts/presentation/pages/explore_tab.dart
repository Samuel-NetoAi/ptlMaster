import 'dart:async';

import 'package:go_router/go_router.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/widgets/error_state_view.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/home/presentation/pages/content_detail_page.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';

import '../providers/short_providers.dart';
import '../widgets/explore_section_header.dart';
import '../../data/hidden_shorts_storage.dart';
import '../../../../app/widgets/center_toast.dart';
import '../widgets/short_page_widgets.dart';
import '../widgets/short_safety_sheet.dart';

import '../../data/models/short_video.dart';
import '../../data/shorts_audio_preference.dart';
import '../../data/tv_sim_explore_feed_source.dart';
import '../../domain/explore_feed_source.dart';

// ─── Explorar Tab ─────────────────────────────────────────────────────────

/// Superfície canônica instanciada pelo ChannelShell de qualquer canal.
class ExploreTab extends ConsumerStatefulWidget {
  const ExploreTab({
    super.key,
    required this.active,
    required this.onLinhaTap,
    required this.onComunidadeTap,
    this.onSearchTap,
    this.feedSource = tvSimExploreFeedSource,
  });

  final bool active;

  /// Troca para a página auxiliar Linha — acionada pelo cabeçalho.
  final VoidCallback onLinhaTap;

  /// Troca para a página auxiliar Comunidade no shell do canal.
  final VoidCallback onComunidadeTap;

  /// Abre a busca contextual. Canais parceiros podem injetar o callback para
  /// preservar a fonte de catálogo correta; a TV Sim usa a rota padrão.
  final ValueChanged<String?>? onSearchTap;

  /// Origem dos shorts e de suas ações. O layout permanece idêntico entre
  /// tenants; somente esta porta muda.
  final ExploreFeedSource feedSource;

  @override
  ConsumerState<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends ConsumerState<ExploreTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  late final PageController _pageController;
  final Map<int, VideoPlayerController> _controllers = {};
  final Set<int> _initializingControllers = {};
  final Set<int> _failedControllers = {};
  final Set<VideoPlayerController> _restartingControllers = {};
  final List<ShortVideo> _items = [];
  final Set<String> _viewedThisSession = {};

  /// Dispensados ou denunciados: somem do feed (e, se já carregados, viram
  /// um aviso no lugar do vídeo).
  Set<String> _hiddenIds = {};
  String? _nextCursor;
  String? _feedError;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  int _currentIndex = 0;
  int _feedGeneration = 0;
  int _controllerGeneration = 0;
  bool _routeVisible = true;
  bool get _canPlay => widget.active && _routeVisible;

  // Duração mínima assistida (se o short não completar um loop antes disso)
  // para contar como view — proporcional ao tamanho de um short, não aos
  // 30s usados para conteúdo longo.
  static const _minWatchTimeForView = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
    unawaited(_loadInitialFeed());
    ShortsAudioPreference.instance.addListener(_applyMuteToAllControllers);
    unawaited(
      ShortsAudioPreference.instance.load().then((_) {
        if (mounted) _applyMuteToAllControllers();
      }),
    );
  }

  void _releaseControllers() {
    _controllerGeneration++;
    final previous = _controllers.values.toList();
    _controllers.clear();
    _initializingControllers.clear();
    _failedControllers.clear();
    for (final controller in previous) {
      unawaited(controller.dispose());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.of(context)?.isCurrent ?? true;
    if (_routeVisible == visible) return;
    _routeVisible = visible;
    if (_canPlay) {
      unawaited(_primeControllersAround(_currentIndex));
    } else {
      _releaseControllers();
    }
  }

  @override
  void didUpdateWidget(covariant ExploreTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      unawaited(_primeControllersAround(_currentIndex));
      _playVisible();
    } else if (oldWidget.active && !widget.active) {
      _releaseControllers();
    }
  }

  @override
  void dispose() {
    ShortsAudioPreference.instance.removeListener(_applyMuteToAllControllers);
    _pageController.dispose();
    _motion.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _applyMuteToAllControllers() {
    final volume = ShortsAudioPreference.instance.isMuted ? 0.0 : 1.0;
    for (final controller in _controllers.values) {
      unawaited(controller.setVolume(volume));
    }
  }

  Future<void> _loadInitialFeed({int retries = 2}) async {
    final generation = _feedGeneration;
    try {
      final hidden = await HiddenShortsStorage.instance.load();
      final page = await widget.feedSource.getFeed(perPage: 8);
      if (!mounted || generation != _feedGeneration) return;
      setState(() {
        _hiddenIds = hidden;
        _items
          ..clear()
          ..addAll(page.items.where((item) => !hidden.contains(item.id)));
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
        _loading = false;
        _feedError = null;
      });
      unawaited(_primeControllersAround(0));
    } catch (_) {
      if (!mounted || generation != _feedGeneration) return;
      if (retries > 0) {
        // Retry automático antes de mostrar o erro ao usuário.
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (mounted && generation == _feedGeneration) {
          await _loadInitialFeed(retries: retries - 1);
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _feedError =
            'Não foi possível carregar os vídeos.\nVerifique sua conexão.';
      });
    }
  }

  Future<void> _retryFeed() async {
    _feedGeneration++;
    _controllerGeneration++;
    final previousControllers = _controllers.values.toList();
    _controllers.clear();
    _initializingControllers.clear();
    _failedControllers.clear();
    if (_pageController.hasClients) _pageController.jumpToPage(0);
    setState(() {
      _currentIndex = 0;
      _items.clear();
      _hasMore = false;
      _nextCursor = null;
      _loadingMore = false;
      _loading = true;
      _feedError = null;
    });
    for (final controller in previousControllers) {
      unawaited(controller.dispose());
    }
    await _loadInitialFeed();
  }

  Future<void> _loadMoreIfNeeded() async {
    if (!_hasMore || _loadingMore || _currentIndex < _items.length - 4) return;
    final generation = _feedGeneration;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.feedSource.getFeed(
        cursor: _nextCursor,
        perPage: 8,
      );
      if (!mounted || generation != _feedGeneration) return;
      setState(() {
        final knownIds = _items.map((item) => item.id).toSet();
        _items.addAll(
          page.items.where(
            (item) => !_hiddenIds.contains(item.id) && knownIds.add(item.id),
          ),
        );
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
      });
    } catch (_) {
      if (!mounted || generation != _feedGeneration) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Não foi possível carregar mais vídeos.'),
          action: SnackBarAction(
            label: 'Tentar novamente',
            onPressed: () {
              unawaited(_loadMoreIfNeeded());
            },
          ),
        ),
      );
    } finally {
      if (mounted && generation == _feedGeneration) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _primeControllersAround(int index) async {
    if (!_canPlay) return;
    final generation = _controllerGeneration;
    final wanted = <int>{
      for (var i = index - 1; i <= index + 2; i++)
        if (i >= 0 && i < _items.length) i,
    };

    for (final existing in _controllers.keys.toList()) {
      if (!wanted.contains(existing)) {
        final controller = _controllers.remove(existing);
        await controller?.dispose();
        if (!mounted || generation != _controllerGeneration) return;
      }
    }

    // Permite retry para vídeos que falharam antes mas agora estão na janela.
    for (final i in wanted) {
      _failedControllers.remove(i);
    }

    for (final target in wanted) {
      unawaited(_ensureController(target));
    }
  }

  Future<void> _ensureController(int index) async {
    if (!_canPlay ||
        _controllers.containsKey(index) ||
        _initializingControllers.contains(index) ||
        _failedControllers.contains(index) ||
        index < 0 ||
        index >= _items.length) {
      return;
    }

    final generation = _controllerGeneration;
    final url = _items[index].videoUrl;
    if (url.isEmpty) {
      _failedControllers.add(index);
      if (mounted) setState(() {});
      return;
    }

    _initializingControllers.add(index);
    if (mounted) setState(() {});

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
      if (!mounted || !_canPlay || generation != _controllerGeneration) {
        await controller.dispose();
        return;
      }
      controller.addListener(() => _handleVideoTick(index, controller));
      _controllers[index] = controller;
      if (_canPlay && index == _currentIndex) {
        unawaited(controller.play());
      }
    } catch (_) {
      if (generation == _controllerGeneration) _failedControllers.add(index);
      await controller.dispose();
    } finally {
      if (generation == _controllerGeneration) {
        _initializingControllers.remove(index);
        if (mounted) setState(() {});
      }
    }
  }

  // Nota: este listener NÃO dá setState() a cada tick — a barra de progresso
  // e o botão de play/pause escutam o controller diretamente via
  // AnimatedBuilder (ver ShortProgressBar em short_page_widgets.dart), então
  // reconstroem só a si mesmos em vez da subtree inteira do short (header,
  // action rail, legenda) várias vezes por segundo.
  void _handleVideoTick(int index, VideoPlayerController controller) {
    if (!mounted || _controllers[index] != controller) return;
    final value = controller.value;
    if (!value.isInitialized) return;

    final declaredSeconds = index >= 0 && index < _items.length
        ? _items[index].durationSeconds
        : 30;
    final limit = shortDurationLimit(
      declaredSeconds: declaredSeconds,
      nativeDuration: value.duration,
    );
    final completedLoop =
        value.isCompleted || (limit > Duration.zero && value.position >= limit);
    if (completedLoop && _canPlay && index == _currentIndex) {
      unawaited(_restartVisibleShort(index, controller));
    }

    // Conta como view ao completar 1 loop OU após alguns segundos assistidos
    // — o que vier primeiro. Threshold de tempo evita que shorts mais longos
    // (perto de 30s) nunca registrem view enquanto o usuário ainda assiste
    // a primeira passada.
    if (completedLoop || value.position >= _minWatchTimeForView) {
      _registerViewIfNeeded(index);
    }
  }

  void _registerViewIfNeeded(int index) {
    if (index < 0 || index >= _items.length) return;
    final shortId = _items[index].id;
    if (!_viewedThisSession.add(shortId)) return; // já registrada
    unawaited(widget.feedSource.registerView(shortId));
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
    unawaited(_primeControllersAround(index));
    _playVisible(restart: true);
    unawaited(_loadMoreIfNeeded());
  }

  void _playVisible({bool restart = false}) {
    for (final entry in _controllers.entries) {
      if (_canPlay && entry.key == _currentIndex && !_isHidden(entry.key)) {
        if (restart) {
          unawaited(_restartVisibleShort(entry.key, entry.value));
        } else {
          unawaited(entry.value.play());
        }
      } else {
        unawaited(entry.value.pause());
      }
    }
  }

  Future<void> _restartVisibleShort(
    int index,
    VideoPlayerController controller,
  ) async {
    if (!_restartingControllers.add(controller)) return;
    final generation = _controllerGeneration;
    try {
      await controller.pause();
      await controller.seekTo(Duration.zero);
      // A rolagem pode ter mudado de página enquanto o seek estava pendente.
      if (mounted &&
          _canPlay &&
          generation == _controllerGeneration &&
          index == _currentIndex &&
          _controllers[index] == controller) {
        await controller.play();
      }
    } catch (_) {
      // Controllers podem ser descartados durante rolagem rápida ou saída.
    } finally {
      _restartingControllers.remove(controller);
    }
  }

  /// Toca/pausa o vídeo atual — chamado ao tocar em qualquer parte da tela
  /// (os ícones da action rail/legenda/progresso ficam sempre visíveis, sem
  /// overlay de mostrar/esconder).
  Future<void> _togglePlayback() async {
    final controller = _controllers[_currentIndex];
    if (controller == null || !controller.value.isInitialized) return;

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  void _openContextualSearch() {
    final query = _items.isEmpty || _currentIndex >= _items.length
        ? null
        : contextualSearchQuery(_items[_currentIndex]);
    final callback = widget.onSearchTap;
    if (callback != null) {
      callback(query);
      return;
    }
    context.push(SearchPage.location(initialQuery: query));
  }

  void _toggleVolume() {
    unawaited(ShortsAudioPreference.instance.toggle());
  }

  Future<void> _toggleFavorite(int index) async {
    if (index < 0 || index >= _items.length) return;
    final shortId = _items[index].id;
    await ref.read(shortFavoritesControllerProvider.notifier).toggle(shortId);
  }

  void _openRelatedContent(int index) {
    if (index < 0 || index >= _items.length) return;
    final related = _items[index].relatedContent;
    if (related == null) {
      _showExploreSnack('Este vídeo ainda não tem um conteúdo relacionado.');
      return;
    }
    context.push('${ContentDetailPage.routeName}/${related.id}');
  }

  bool _isHidden(int index) =>
      index >= 0 &&
      index < _items.length &&
      _hiddenIds.contains(_items[index].id);

  Future<void> _openSafety(int index) async {
    if (index < 0 || index >= _items.length) return;
    final short = _items[index];
    final action = await showShortSafetySheet(context);
    if (!mounted || action == null) return;
    switch (action) {
      case ShortSafetyAction.interested:
        unawaited(
          _sendSafely(
            () => widget.feedSource.setInterest(short.id, interested: true),
          ),
        );
        _showExploreSnack('Obrigado! Vamos levar isso em conta.');
      case ShortSafetyAction.notInterested:
        final choice = await showNotInterestedSheet(context, short);
        if (!mounted) return;
        final sending = _sendSafely(
          () => widget.feedSource.setInterest(
            short.id,
            interested: false,
            reason: choice.reason.code,
            note: choice.note,
          ),
        );
        _showUndo(
          notInterestedMessage(choice.reason, short),
          short.id,
          // Espera o envio terminar: o "desfazer" não pode chegar antes.
          undo: () async {
            await sending;
            await widget.feedSource.clearInterest(short.id);
          },
        );
        await _hideShort(index);
      case ShortSafetyAction.report:
        final reason = await showShortReportReasonSheet(context);
        if (!mounted || reason == null) return;
        final sent = await _sendSafely(
          () => widget.feedSource.reportShort(short.id, reason.code),
        );
        if (!mounted) return;
        // Quem denuncia não quer continuar vendo o vídeo, mesmo se o envio
        // falhar — mas a mensagem não pode fingir que a denúncia chegou.
        _showUndo(
          sent
              ? 'Denúncia enviada. Obrigado por ajudar a manter a TV SIM segura.'
              : 'Não foi possível enviar a denúncia agora. O vídeo foi ocultado para você.',
          short.id,
          undo: sent ? () => widget.feedSource.withdrawReport(short.id) : null,
        );
        await _hideShort(index);
    }
  }

  /// Aviso com "Desfazer" para toque acidental: o vídeo volta ao feed no
  /// mesmo lugar e a opinião/denúncia é retirada do servidor.
  void _showUndo(
    String message,
    String shortId, {
    required Future<void> Function()? undo,
  }) {
    showCenterToast(
      context,
      message,
      actionLabel: 'Desfazer',
      onAction: () {
        if (undo != null) unawaited(_sendSafely(undo));
        unawaited(_restoreShort(shortId));
      },
    );
  }

  Future<void> _restoreShort(String shortId) async {
    unawaited(
      HiddenShortsStorage.instance.unhide(shortId).catchError((Object _) {}),
    );
    if (!mounted) return;
    final index = _items.indexWhere((item) => item.id == shortId);
    setState(() => _hiddenIds = {..._hiddenIds}..remove(shortId));
    if (index < 0 || !_pageController.hasClients) return;
    await _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<bool> _sendSafely(Future<void> Function() send) async {
    try {
      await send();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _hideShort(int index) async {
    final id = _items[index].id;
    setState(() => _hiddenIds = {..._hiddenIds, id});
    _controllers[index]?.pause();
    // Gravar no aparelho não pode travar a tela: o vídeo já sumiu da sessão.
    unawaited(HiddenShortsStorage.instance.hide(id).catchError((Object _) {}));
    if (index == _currentIndex &&
        index < _items.length - 1 &&
        _pageController.hasClients) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _shareShort(int index) async {
    if (!widget.feedSource.supportsExternalShare) {
      _showExploreSnack(
        'O compartilhamento será liberado quando este feed for publicado.',
      );
      return;
    }
    await shareShort(context, _items[index]);
  }

  /// Avisos do Explorar aparecem no meio da tela.
  void _showExploreSnack(String message) => showCenterToast(context, message);

  @override
  Widget build(BuildContext context) {
    // Cabeçalho (chips de navegação Tendência/Comunidade/Linha)
    // fica fora do switch de estado do feed de propósito: antes vivia só
    // dentro do branch de feed populado, o que deixava Comunidades
    // inalcançável sempre que o feed vinha vazio — nenhuma forma de sair da
    // aba a não ser pela barra inferior (achado crítico da QA TV-110). Chrome
    // de navegação não pode depender de haver conteúdo pra mostrar.
    return ColoredBox(
      key: const ValueKey('canonical-explore-surface'),
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildBody(context),
          Positioned(
            top:
                MediaQuery.paddingOf(context).top +
                ShortOverlayMetrics.headerTop,
            left: 13,
            right: 13,
            child: ExploreSectionHeader(
              selected: ExploreSection.tendencia,
              onSelectTendencia: () {
                if (!_loading) unawaited(_retryFeed());
              },
              onSelectComunidade: widget.onComunidadeTap,
              onSelectLinha: widget.onLinhaTap,
              // Busca no canto direito, como na referência.
              trailing: IconButton(
                key: const ValueKey('explore-context-search'),
                onPressed: _openContextualSearch,
                tooltip: 'Buscar conteúdo relacionado',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.search_rounded,
                  color: Colors.white,
                  size: 22,
                  shadows: [
                    Shadow(
                      blurRadius: 8,
                      color: Color(0xAA000000),
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_loadingMore)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 48,
              right: 18,
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const _ExploreSkeletonLoader();
    }

    if (_feedError != null) {
      return ErrorStateView.feed(message: _feedError!, onRetry: _retryFeed);
    }

    if (_items.isEmpty) {
      return const Center(
        child: Text(
          'Nenhum short disponível no momento.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    final favoriteIds =
        ref.watch(shortFavoritesControllerProvider).value ?? const <String>{};

    return PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      onPageChanged: _onPageChanged,
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final short = _items[index];
        if (_hiddenIds.contains(short.id)) {
          return const _HiddenShortNotice();
        }
        return ListenableBuilder(
          listenable: ShortsAudioPreference.instance,
          builder: (context, _) => ShortPageView(
            short: short,
            controller: _controllers[index],
            isCurrent: index == _currentIndex,
            initializing: _initializingControllers.contains(index),
            failed: _failedControllers.contains(index),
            motion: _motion,
            isMuted: ShortsAudioPreference.instance.isMuted,
            isFavorite: favoriteIds.contains(short.id),
            onTap: _togglePlayback,
            onVolumeTap: _toggleVolume,
            onFavoriteTap: () => _toggleFavorite(index),
            onShareTap: () => _shareShort(index),
            onPlayTap: () => _openRelatedContent(index),
            onMoreTap: () => _openSafety(index),
          ),
        );
      },
    );
  }
}

/// Escolhe a consulta que melhor representa o short atual sem exigir um novo
/// endpoint. O vínculo criado no item 18 fornece o título exato do programa;
/// `creator` e `hashtags` mantêm a busca útil para feeds ainda não vinculados.
String? contextualSearchQuery(ShortVideo short) {
  final candidates = <String?>[
    short.relatedContent?.title,
    short.creator,
    ...short.hashtags,
    short.title,
  ];

  for (final candidate in candidates) {
    var normalized = candidate?.trim() ?? '';
    while (normalized.startsWith('@') || normalized.startsWith('#')) {
      normalized = normalized.substring(1).trimLeft();
    }
    if (normalized.isNotEmpty) return normalized;
  }
  return null;
}

/// No lugar de um vídeo dispensado ou denunciado nesta sessão.
class _HiddenShortNotice extends StatelessWidget {
  const _HiddenShortNotice();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      key: const ValueKey('explore-hidden-short'),
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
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
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Deslize para continuar.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Explore Skeleton ─────────────────────────────────────────────────────

class _ExploreSkeletonLoader extends StatelessWidget {
  const _ExploreSkeletonLoader();

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Com Scaffold.extendBody, bottomInset aqui já é a altura TOTAL
    // renderizada do bottomNavigationBar (não só a safe area) — ver
    // MotionBottomBar.pillTopInset. Subtrai o respiro de cima da pílula
    // pra achar o topo real dela; os overlays ancoram a partir daí.
    final bottomNavClearance = bottomInset - MotionBottomBar.pillTopInset;

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Fake video area
          const SkeletonBox(dark: true, borderRadius: 0),

          // Fake action rail (right side)
          Positioned(
            right: 12,
            bottom: bottomNavClearance + 40,
            child: Column(
              children: [
                ...List.generate(
                  4,
                  (_) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      children: const [
                        SkeletonBox(
                          dark: true,
                          width: 28,
                          height: 28,
                          borderRadius: 14,
                        ),
                        SizedBox(height: 5),
                        SkeletonBox(
                          dark: true,
                          width: 24,
                          height: 9,
                          borderRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Fake caption (bottom left)
          Positioned(
            left: 14,
            right: 80,
            bottom: bottomNavClearance + 28,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(dark: true, height: 14, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBox(dark: true, height: 12, borderRadius: 5),
                SizedBox(height: 5),
                SkeletonBox(
                  dark: true,
                  width: 160,
                  height: 12,
                  borderRadius: 5,
                ),
              ],
            ),
          ),

          // Fake progress bar
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomNavClearance + 8,
            child: const SkeletonBox(dark: true, height: 3, borderRadius: 2),
          ),
          // Sem skeleton de chips aqui de propósito: o header real (chips
          // de navegação Tendência/Comunidade/Linha) agora
          // renderiza por cima em qualquer estado (ver ExploreTab.build),
          // então uma segunda fileira de chips fantasma nesta mesma posição
          // só duplicaria visualmente o que já está ali de verdade.
        ],
      ),
    );
  }
}
