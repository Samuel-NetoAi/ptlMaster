import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/widgets/error_state_view.dart';
import 'package:apptvsim/app/widgets/initials_avatar.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/linha/data/models/linha_post.dart'
    show linhaRelativeTime;
import 'package:apptvsim/features/linha/presentation/widgets/linha_media.dart';
import 'package:apptvsim/features/shorts/presentation/pages/short_detail_page.dart';

import '../../../auth/data/auth_repository.dart';
import '../../data/community_repository.dart';
import '../../data/models/community.dart';
import '../../data/models/community_member.dart';
import '../../data/models/community_post.dart';

enum _Membership { checking, member, notMember }

/// Detalhe de uma comunidade (Issue 107): entrar, convidar membros (admin),
/// e as abas privadas "Linha" e "Tendências" — só visíveis para membros
/// ativos (o backend retorna 403 pra quem não é; usamos isso como sinal
/// pra saber se o usuário já está dentro, já que a Community em si não
/// expõe esse dado além de `is_admin`).
class CommunityDetailPage extends StatefulWidget {
  const CommunityDetailPage({super.key, required this.communityId});

  final String communityId;

  @override
  State<CommunityDetailPage> createState() => _CommunityDetailPageState();
}

class _CommunityDetailPageState extends State<CommunityDetailPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _scrollController = ScrollController();
  final _composerController = TextEditingController();

  Community? _community;
  bool _loadingCommunity = true;
  String? _communityError;

  _Membership _membership = _Membership.checking;
  bool _joining = false;
  bool _joinRequested = false;

  final List<CommunityPost> _posts = [];
  String? _postsCursor;
  bool _postsHasMore = false;
  bool _postsLoadingMore = false;
  bool _posting = false;

  List<CommunityTrendingPost> _trending = const [];
  bool _trendingLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _scrollController.addListener(_onScroll);
    unawaited(_loadCommunity());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _composerController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_postsHasMore || _postsLoadingMore || !_scrollController.hasClients) {
      return;
    }
    final threshold = _scrollController.position.maxScrollExtent - 400;
    if (_scrollController.position.pixels >= threshold) {
      unawaited(_loadMorePosts());
    }
  }

  Future<void> _loadCommunity() async {
    setState(() {
      _loadingCommunity = true;
      _communityError = null;
    });
    try {
      final community = await CommunityRepository.instance.show(
        widget.communityId,
      );
      if (!mounted) return;
      setState(() {
        _community = community;
        _loadingCommunity = false;
      });
      if (community.isAdmin) {
        setState(() => _membership = _Membership.member);
        unawaited(_loadPosts());
        unawaited(_loadTrending());
      } else {
        unawaited(_checkMembershipViaPosts());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCommunity = false;
        _communityError = 'Não foi possível carregar a comunidade.';
      });
    }
  }

  /// Só sabemos se o usuário já é membro (não-admin) tentando buscar a
  /// Linha: 200 confirma; 403 confirma que não é.
  Future<void> _checkMembershipViaPosts() async {
    try {
      final page = await CommunityRepository.instance.posts(widget.communityId);
      if (!mounted) return;
      setState(() {
        _membership = _Membership.member;
        _posts
          ..clear()
          ..addAll(page.items);
        _postsHasMore = page.hasMore;
        _postsCursor = page.nextCursor;
      });
      unawaited(_loadTrending());
    } on DioException catch (_) {
      if (!mounted) return;
      setState(() => _membership = _Membership.notMember);
    } catch (_) {
      if (!mounted) return;
      setState(() => _membership = _Membership.notMember);
    }
  }

  Future<void> _loadPosts() async {
    try {
      final page = await CommunityRepository.instance.posts(widget.communityId);
      if (!mounted) return;
      setState(() {
        _posts
          ..clear()
          ..addAll(page.items);
        _postsHasMore = page.hasMore;
        _postsCursor = page.nextCursor;
      });
    } catch (_) {
      // Silencioso — a lista fica vazia e o usuário pode puxar pra
      // atualizar novamente via pull-to-refresh.
    }
  }

  Future<void> _loadMorePosts() async {
    setState(() => _postsLoadingMore = true);
    try {
      final page = await CommunityRepository.instance.posts(
        widget.communityId,
        cursor: _postsCursor,
      );
      if (!mounted) return;
      setState(() {
        _posts.addAll(page.items);
        _postsHasMore = page.hasMore;
        _postsCursor = page.nextCursor;
        _postsLoadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _postsLoadingMore = false);
    }
  }

  Future<void> _loadTrending() async {
    setState(() => _trendingLoading = true);
    try {
      final results = await CommunityRepository.instance.trending(
        widget.communityId,
      );
      if (!mounted) return;
      setState(() {
        _trending = results;
        _trendingLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _trendingLoading = false);
    }
  }

  Future<void> _join() async {
    setState(() => _joining = true);
    try {
      final membership = await CommunityRepository.instance.join(
        widget.communityId,
      );
      if (!mounted) return;
      if (membership.status == CommunityMemberStatus.active) {
        setState(() {
          _joining = false;
          _membership = _Membership.member;
        });
        unawaited(_loadPosts());
        unawaited(_loadTrending());
      } else {
        setState(() {
          _joining = false;
          _joinRequested = true;
        });
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _joining = false);
      _showSnack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _joining = false);
      _showSnack('Não foi possível entrar na comunidade.');
    }
  }

  Future<void> _submitPost() async {
    final body = _composerController.text.trim();
    if (body.isEmpty || _posting) return;
    setState(() => _posting = true);
    try {
      final post = await CommunityRepository.instance.createPost(
        widget.communityId,
        body: body,
      );
      if (!mounted) return;
      setState(() {
        _posts.insert(0, post);
        _composerController.clear();
        _posting = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _posting = false);
      _showSnack(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _posting = false);
      _showSnack('Não foi possível publicar.');
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openInvite() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _InviteMemberSheet(communityId: widget.communityId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _community?.name ?? 'Comunidade',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                    ),
                  ),
                  if (_community?.isAdmin == true)
                    IconButton(
                      onPressed: _openInvite,
                      tooltip: 'Convidar membros',
                      icon: const Icon(
                        Icons.person_add_alt_1_rounded,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loadingCommunity) {
      return const _CommunityDetailSkeleton();
    }
    if (_communityError != null || _community == null) {
      return ErrorStateView.feed(
        message: _communityError ?? 'Comunidade não encontrada.',
        onRetry: _loadCommunity,
      );
    }

    final community = _community!;

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    community.isPrivate
                        ? Icons.lock_rounded
                        : Icons.public_rounded,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    community.isPrivate ? 'Privada' : 'Pública',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    Icons.groups_rounded,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${community.memberCount} membros',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              if (community.description != null &&
                  community.description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  community.description!,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ],
              if (_membership != _Membership.member) ...[
                const SizedBox(height: 14),
                if (_joinRequested)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                    child: Text(
                      'Solicitação enviada — aguardando aprovação de um '
                      'admin da comunidade.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 13,
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _membership == _Membership.checking || _joining
                          ? null
                          : _join,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: _joining
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AppTheme.onPrimaryAccent,
                              ),
                            )
                          : Text(
                              community.isPrivate
                                  ? 'Solicitar entrada'
                                  : 'Participar',
                            ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.55),
          indicatorColor: Colors.white,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: Colors.white.withValues(alpha: 0.06),
          labelStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
          tabs: const [
            Tab(text: 'Linha'),
            Tab(text: 'Tendências'),
          ],
        ),
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.62,
          child: TabBarView(
            controller: _tabController,
            children: [_buildLinhaTab(context), _buildTrendingTab(context)],
          ),
        ),
      ],
    );
  }

  Widget _buildLinhaTab(BuildContext context) {
    if (_membership == _Membership.checking) {
      return const _CommunityPostSkeletonList();
    }
    if (_membership == _Membership.notMember) {
      return _buildGate();
    }

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _composerController,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Compartilhar algo com a comunidade…',
                    filled: true,
                    fillColor: const Color(0xFF222529),
                    hintStyle: TextStyle(
                      color: Colors.white.withValues(alpha: 0.4),
                      fontSize: 13.5,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                        color: theme.colorScheme.primary,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _posting ? null : _submitPost,
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  padding: EdgeInsets.zero,
                ),
                icon: _posting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: _posts.isEmpty
              ? const ErrorStateView(
                  message:
                      'Nenhum post ainda. Seja o primeiro a compartilhar '
                      'algo aqui.',
                  messageStyle: TextStyle(color: Colors.white70),
                  padding: EdgeInsets.all(24),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  itemCount: _posts.length + (_postsHasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= _posts.length) {
                      return const _CommunityPostSkeletonTile();
                    }
                    return _CommunityPostTile(post: _posts[index]);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTrendingTab(BuildContext context) {
    if (_membership == _Membership.checking) {
      return const _CommunityPostSkeletonList();
    }
    if (_membership == _Membership.notMember) {
      return _buildGate();
    }
    if (_trendingLoading) {
      return ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 14),
        itemCount: 3,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SkeletonBox(height: 84, borderRadius: 12, dark: true),
        ),
      );
    }
    if (_trending.isEmpty) {
      return const ErrorStateView(
        message:
            'Ainda não há posts suficientes pra formar um ranking de '
            'tendências.',
        messageStyle: TextStyle(color: Colors.white70),
        padding: EdgeInsets.all(24),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      itemCount: _trending.length,
      itemBuilder: (context, index) =>
          _CommunityPostTile(post: _trending[index].post, rank: index + 1),
    );
  }

  Widget _buildGate() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, color: Colors.white38, size: 36),
            SizedBox(height: 12),
            Text(
              'Conteúdo exclusivo para membros. Participe da comunidade '
              'pra ver a Linha e as Tendências.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityDetailSkeleton extends StatelessWidget {
  const _CommunityDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final textWidth = MediaQuery.sizeOf(context).width - 40;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  SkeletonBox(
                    width: 62,
                    height: 13,
                    borderRadius: 4,
                    dark: true,
                  ),
                  SizedBox(width: 14),
                  SkeletonBox(
                    width: 92,
                    height: 13,
                    borderRadius: 4,
                    dark: true,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SkeletonBox(
                width: textWidth,
                height: 13,
                borderRadius: 4,
                dark: true,
              ),
              const SizedBox(height: 7),
              SkeletonBox(
                width: textWidth * 0.6,
                height: 13,
                borderRadius: 4,
                dark: true,
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Row(
            children: [
              SkeletonBox(width: 48, height: 14, borderRadius: 4, dark: true),
              SizedBox(width: 24),
              SkeletonBox(width: 96, height: 14, borderRadius: 4, dark: true),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: Colors.white.withValues(alpha: 0.06),
        ),
        const Expanded(child: _CommunityPostSkeletonList()),
      ],
    );
  }
}

class _CommunityPostSkeletonList extends StatelessWidget {
  const _CommunityPostSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: 4,
      itemBuilder: (_, _) => const _CommunityPostSkeletonTile(),
    );
  }
}

class _CommunityPostSkeletonTile extends StatelessWidget {
  const _CommunityPostSkeletonTile();

  @override
  Widget build(BuildContext context) {
    final textWidth = MediaQuery.sizeOf(context).width - 74;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(
            width: 34,
            height: 34,
            borderRadius: 17,
            dark: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SkeletonBox(
                      width: textWidth * 0.4,
                      height: 13,
                      borderRadius: 4,
                      dark: true,
                    ),
                    const SizedBox(width: 8),
                    const SkeletonBox(
                      width: 40,
                      height: 11,
                      borderRadius: 4,
                      dark: true,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SkeletonBox(
                  width: textWidth,
                  height: 12,
                  borderRadius: 4,
                  dark: true,
                ),
                const SizedBox(height: 6),
                SkeletonBox(
                  width: textWidth * 0.6,
                  height: 12,
                  borderRadius: 4,
                  dark: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommunityPostTile extends StatelessWidget {
  const _CommunityPostTile({required this.post, this.rank});

  final CommunityPost post;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRepost = post.repostOf != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (rank != null) ...[
                  SizedBox(
                    width: 18,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.35),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                InitialsAvatar(
                  radius: 18,
                  imageUrl: post.user.avatarUrl,
                  text: post.user.name.isNotEmpty
                      ? post.user.name[0].toUpperCase()
                      : '?',
                  textStyle: const TextStyle(fontSize: 13),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isRepost) ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.repeat_rounded,
                              size: 12,
                              color: Colors.white.withValues(alpha: 0.4),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Repost',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.4),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        post.user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  linhaRelativeTime(post.createdAt),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (isRepost) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _RepostCard(repost: post.repostOf!),
            ),
          ] else ...[
            if (post.body != null && post.body!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  post.body!,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (post.mediaUrl != null) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: LinhaMediaImage(
                      url: post.mediaUrl!,
                      fallbackColor: const Color(0xFF17191C),
                    ),
                  ),
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(
                  Icons.remove_red_eye_outlined,
                  size: 13,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                const SizedBox(width: 4),
                Text(
                  '${post.viewsCount}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            thickness: 1,
            indent: 16,
            endIndent: 16,
            color: theme.colorScheme.primary.withValues(alpha: 0.06),
          ),
        ],
      ),
    );
  }
}

/// Card de um repost de short dentro da Linha/Tendências da comunidade —
/// toca pra abrir o short original (mesma rota usada em qualquer outro lugar
/// do app, então o fallback cross-canal de [ShortsRepository.getById] já
/// cobre um membro logado num canal diferente do dono do short). O selo
/// "Repost" fica no cabeçalho do post (mesma convenção do X/Twitter), não
/// sobre a mídia — o thumbnail fica limpo, só com o play centralizado.
class _RepostCard extends StatelessWidget {
  const _RepostCard({required this.repost});

  final RepostSummary repost;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('${ShortDetailPage.routeName}/${repost.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (repost.thumbnailUrl != null)
                    LinhaMediaImage(
                      url: repost.thumbnailUrl!,
                      fallbackColor: const Color(0xFF17191C),
                    )
                  else
                    const ColoredBox(color: Color(0xFF17191C)),
                  Center(
                    child: Icon(
                      Icons.play_circle_fill_rounded,
                      color: Colors.white.withValues(alpha: 0.9),
                      size: 40,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            repost.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteMemberSheet extends StatefulWidget {
  const _InviteMemberSheet({required this.communityId});

  final String communityId;

  @override
  State<_InviteMemberSheet> createState() => _InviteMemberSheetState();
}

class _InviteMemberSheetState extends State<_InviteMemberSheet> {
  final _emailController = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Digite o e-mail de quem você quer convidar.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await CommunityRepository.instance.invite(
        widget.communityId,
        email: email,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Convite enviado.')));
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Não foi possível enviar o convite.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Convidar membro',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white, fontSize: 14.5),
            decoration: InputDecoration(
              hintText: 'E-mail do convidado',
              filled: true,
              fillColor: const Color(0xFF222529),
              hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.4),
                fontSize: 14.5,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: theme.colorScheme.primary,
                  width: 1.4,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _sending ? null : _send,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppTheme.onPrimaryAccent,
                      ),
                    )
                  : const Text('Convidar'),
            ),
          ),
        ],
      ),
    );
  }
}
