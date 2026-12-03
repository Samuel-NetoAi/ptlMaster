import 'dart:async';

import 'package:flutter/material.dart';

import 'package:apptvsim/app/widgets/error_state_view.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/shorts/presentation/widgets/explore_section_header.dart';

import '../../data/linha_repository.dart';
import '../../data/models/linha_post.dart';
import '../linha_feed_interactions.dart';
import '../widgets/linha_action_button.dart';
import '../widgets/linha_media.dart';
import 'linha_post_viewer_page.dart';

/// Aba "Linha do Tempo" (Issue 106) — feed contínuo estilo Instagram. Consome
/// [LinhaRepository], hoje mockado (endpoint real ainda não existe —
/// ver comentário no repositório), com paginação por cursor e preload
/// perto do fim da lista.
///
/// Só instanciado por [MainShellPage].
class LinhaTab extends StatefulWidget {
  const LinhaTab({
    super.key,
    required this.active,
    required this.onTendenciaTap,
    required this.onComunidadeTap,
  });

  /// Se esta aba é a que está visível no momento no MainShellPage. Como as
  /// páginas ficam todas montadas de uma vez num IndexedStack, sem este
  /// gate o load inicial dispararia junto com Home/Explorar/Comunidade
  /// assim que o app abre, competindo pelo mesmo backend logo na
  /// abertura (ver mesmo problema resolvido em CommunitiesHubPage).
  final bool active;

  /// Troca pra aba Tendência (Explorar) — acionado pela opção "Tendência"
  /// do cabeçalho compartilhado (ExploreSectionHeader).
  final VoidCallback onTendenciaTap;

  /// Troca pra aba Comunidade — acionado pela opção "Comunidade" do
  /// cabeçalho compartilhado.
  final VoidCallback onComunidadeTap;

  @override
  State<LinhaTab> createState() => _LinhaTabState();
}

class _LinhaTabState extends State<LinhaTab>
    with LinhaFeedInteractions<LinhaTab> {
  final _scrollController = ScrollController();
  final List<LinhaPost> _items = [];
  String? _nextCursor;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  bool _hasLoadedOnce = false;

  @override
  List<LinhaPost> get linhaItems => _items;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.active) unawaited(_loadInitial());
  }

  @override
  void didUpdateWidget(covariant LinhaTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Só carrega ao entrar na aba pela 1a vez ou re-tenta se a carga
    // anterior falhou — mesmo motivo do gate em CommunitiesHubPage.
    if (!oldWidget.active &&
        widget.active &&
        (!_hasLoadedOnce || _error != null)) {
      unawaited(_loadInitial());
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || !_scrollController.hasClients) return;
    // Preload: dispara a próxima página ~600px antes do fim da lista.
    final threshold = _scrollController.position.maxScrollExtent - 600;
    if (_scrollController.position.pixels >= threshold) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await LinhaRepository.instance.getFeed();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
        _loading = false;
        _hasLoadedOnce = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível carregar a Linha.\nVerifique sua conexão.';
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await LinhaRepository.instance.getFeed(cursor: _nextCursor);
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _hasMore = page.hasMore;
        _nextCursor = page.nextCursor;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  /// Abre o post em tela cheia (Issue 106 — modificação), navegando pra
  /// [LinhaPostViewerPage] com o feed já carregado até aqui; de lá dá pra
  /// seguir arrastando pra cima/baixo entre os posts, com preload próprio
  /// quando chegar perto do fim.
  void _openPost(int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LinhaPostViewerPage(
          initialItems: List.of(_items),
          initialIndex: index,
          initialHasMore: _hasMore,
          initialNextCursor: _nextCursor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 14, 13, 0),
              child: ExploreSectionHeader(
                selected: ExploreSection.linha,
                onSelectTendencia: widget.onTendenciaTap,
                onSelectComunidade: widget.onComunidadeTap,
                onSelectLinha: () {},
              ),
            ),
            const SizedBox(height: 14),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const _LinhaSkeletonList();
    }

    if (_error != null) {
      return ErrorStateView.feed(message: _error!, onRetry: _loadInitial);
    }

    if (_items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Nada por aqui ainda. Volte mais tarde.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadInitial,
      color: Theme.of(context).colorScheme.primary,
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.only(top: 14, bottom: 110),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const _LinhaSkeletonCard();
          }
          return _LinhaPostCard(
            post: _items[index],
            onLikeTap: () => toggleLinhaLike(index),
            // Duplo toque nunca descurte — só curte se ainda não tiver
            // curtido, mesmo padrão do Instagram.
            onDoubleTapLike: () {
              if (!_items[index].userLiked) toggleLinhaLike(index);
            },
            onOpen: () => _openPost(index),
            onCommentTap: () => openLinhaComments(index),
            onShareTap: () => shareLinhaPost(_items[index]),
          );
        },
      ),
    );
  }
}

class _LinhaPostCard extends StatelessWidget {
  const _LinhaPostCard({
    required this.post,
    required this.onLikeTap,
    required this.onDoubleTapLike,
    required this.onOpen,
    required this.onCommentTap,
    required this.onShareTap,
  });

  final LinhaPost post;
  final VoidCallback onLikeTap;
  final VoidCallback onDoubleTapLike;
  final VoidCallback onOpen;
  final VoidCallback onCommentTap;
  final VoidCallback onShareTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  LinhaAvatar(url: post.authorAvatarUrl, radius: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.authorName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          linhaRelativeTime(post.createdAt),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (post.mediaUrl != null) ...[
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 4 / 5,
              // Toque simples abre o post em tela cheia; duplo toque
              // curte (nunca descurte) — mesmo padrão do header.
              child: LinhaDoubleTapLike(
                onDoubleTap: onDoubleTapLike,
                onTap: onOpen,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LinhaMediaImage(
                      url: post.mediaUrl!,
                      fallbackColor: const Color(0xFF17191C),
                    ),
                    if (post.mediaType == 'video')
                      const Center(
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          color: Colors.white70,
                          size: 56,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                LinhaActionButton(
                  icon: post.userLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.userLiked
                      ? const Color(0xFFFF5169)
                      : Colors.white,
                  label: '${post.likesCount}',
                  onTap: onLikeTap,
                  textColor: Colors.white.withValues(alpha: 0.85),
                ),
                const SizedBox(width: 18),
                LinhaActionButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  color: Colors.white,
                  label: '${post.commentsCount}',
                  onTap: onCommentTap,
                  textColor: Colors.white.withValues(alpha: 0.85),
                ),
                const Spacer(),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onShareTap,
                  child: Icon(
                    Icons.share_outlined,
                    color: Colors.white.withValues(alpha: 0.85),
                    size: 20,
                    weight: 700,
                  ),
                ),
              ],
            ),
          ),
          if (post.body != null && post.body!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${post.authorName} ',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    TextSpan(text: post.body),
                  ],
                ),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 13.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Divider(
            height: 1,
            thickness: 1,
            color: theme.colorScheme.primary.withValues(alpha: 0.08),
          ),
        ],
      ),
    );
  }
}

class _LinhaSkeletonList extends StatelessWidget {
  const _LinhaSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.only(top: 14, bottom: 110),
      itemCount: 3,
      itemBuilder: (context, _) => const _LinhaSkeletonCard(),
    );
  }
}

class _LinhaSkeletonCard extends StatelessWidget {
  const _LinhaSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const SkeletonBox(
                  width: 36,
                  height: 36,
                  borderRadius: 18,
                  dark: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(
                        width: MediaQuery.sizeOf(context).width * 0.32,
                        height: 13,
                        borderRadius: 4,
                        dark: true,
                      ),
                      const SizedBox(height: 6),
                      const SkeletonBox(
                        width: 70,
                        height: 11,
                        borderRadius: 4,
                        dark: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const AspectRatio(
            aspectRatio: 4 / 5,
            child: SkeletonBox(borderRadius: 0, dark: true),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                SkeletonBox(width: 58, height: 20, borderRadius: 6, dark: true),
                SizedBox(width: 18),
                SkeletonBox(width: 58, height: 20, borderRadius: 6, dark: true),
                Spacer(),
                SkeletonBox(width: 20, height: 20, borderRadius: 6, dark: true),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(
                  width: MediaQuery.sizeOf(context).width * 0.78,
                  height: 12,
                  borderRadius: 4,
                  dark: true,
                ),
                const SizedBox(height: 7),
                SkeletonBox(
                  width: MediaQuery.sizeOf(context).width * 0.52,
                  height: 12,
                  borderRadius: 4,
                  dark: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.08),
          ),
        ],
      ),
    );
  }
}
