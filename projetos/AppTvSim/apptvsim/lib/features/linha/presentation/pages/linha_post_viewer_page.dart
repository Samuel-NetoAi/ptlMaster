import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/linha_repository.dart';
import '../../data/models/linha_post.dart';
import '../linha_feed_interactions.dart';
import '../widgets/linha_action_button.dart';
import '../widgets/linha_media.dart';

/// Post da Linha em tela cheia (modificação da Issue 106): aberto ao
/// tocar num post do feed. Um `PageView` vertical permite arrastar pra
/// cima/baixo entre os posts, com preload próprio quando chega perto do
/// fim do que já foi carregado.
class LinhaPostViewerPage extends StatefulWidget {
  const LinhaPostViewerPage({
    super.key,
    required this.initialItems,
    required this.initialIndex,
    required this.initialHasMore,
    required this.initialNextCursor,
  });

  final List<LinhaPost> initialItems;
  final int initialIndex;
  final bool initialHasMore;
  final String? initialNextCursor;

  @override
  State<LinhaPostViewerPage> createState() => _LinhaPostViewerPageState();
}

class _LinhaPostViewerPageState extends State<LinhaPostViewerPage>
    with LinhaFeedInteractions<LinhaPostViewerPage> {
  late final PageController _pageController;
  late final List<LinhaPost> _items;
  late bool _hasMore;
  String? _nextCursor;
  bool _loadingMore = false;

  @override
  List<LinhaPost> get linhaItems => _items;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initialItems);
    _hasMore = widget.initialHasMore;
    _nextCursor = widget.initialNextCursor;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    // Preload: dispara a próxima página quando faltam menos de 3 posts
    // carregados à frente.
    if (_hasMore && !_loadingMore && index >= _items.length - 3) {
      unawaited(_loadMore());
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            onPageChanged: _onPageChanged,
            itemCount: _items.length,
            itemBuilder: (context, index) => _LinhaFullscreenPost(
              post: _items[index],
              onLikeTap: () => toggleLinhaLike(index),
              onDoubleTapLike: () {
                if (!_items[index].userLiked) toggleLinhaLike(index);
              },
              onCommentTap: () => openLinhaComments(index),
              onShareTap: () => shareLinhaPost(_items[index]),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 6,
            child: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(
                Icons.close_rounded,
                color: Colors.white,
                size: 26,
                weight: 700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaFullscreenPost extends StatelessWidget {
  const _LinhaFullscreenPost({
    required this.post,
    required this.onLikeTap,
    required this.onDoubleTapLike,
    required this.onCommentTap,
    required this.onShareTap,
  });

  final LinhaPost post;
  final VoidCallback onLikeTap;
  final VoidCallback onDoubleTapLike;
  final VoidCallback onCommentTap;
  final VoidCallback onShareTap;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final hasMedia = post.mediaUrl != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasMedia)
          LinhaDoubleTapLike(
            onDoubleTap: onDoubleTapLike,
            child: LinhaMediaImage(
              url: post.mediaUrl!,
              fallbackColor: const Color(0xFF111316),
            ),
          )
        else
          const ColoredBox(color: Color(0xFF111316)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: hasMedia ? 0.55 : 0.15),
                Colors.transparent,
                Colors.transparent,
                Colors.black.withValues(alpha: 0.85),
              ],
              stops: const [0.0, 0.28, 0.55, 1.0],
            ),
          ),
        ),
        if (!hasMedia)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                post.body ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: bottomInset + 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  LinhaAvatar(
                    url: post.authorAvatarUrl,
                    radius: 20,
                    backgroundColor: Colors.white.withValues(alpha: 0.12),
                    iconColor: Colors.white70,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.authorName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          linhaRelativeTime(post.createdAt),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (hasMedia && post.body != null && post.body!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  post.body!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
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
                    iconSize: 24,
                    gap: 7,
                    fontSize: 13.5,
                  ),
                  const SizedBox(width: 22),
                  LinhaActionButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    color: Colors.white,
                    label: '${post.commentsCount}',
                    onTap: onCommentTap,
                    iconSize: 24,
                    gap: 7,
                    fontSize: 13.5,
                  ),
                  const Spacer(),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onShareTap,
                    child: const Icon(
                      Icons.share_outlined,
                      color: Colors.white,
                      size: 22,
                      weight: 700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
