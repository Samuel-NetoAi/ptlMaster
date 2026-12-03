import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/widgets/initials_avatar.dart';
import '../../../home/presentation/widgets/catalog_widgets.dart';
import '../../../shorts/presentation/pages/short_detail_page.dart';
import '../../data/creator_profile_repository.dart';

class CreatorProfilePage extends StatelessWidget {
  const CreatorProfilePage({super.key, required this.userId});
  static const routeName = '/creators';
  final String userId;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(title: const Text('Perfil'), backgroundColor: Colors.black),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: CreatorProfileSection(userId: userId),
    ),
  );
}

class CreatorProfileSection extends StatefulWidget {
  const CreatorProfileSection({
    super.key,
    required this.userId,
    this.embedded = false,
    this.showHeader = true,
    this.repository = const CreatorProfileRepository(),
  });
  final String userId;
  final bool embedded;

  /// Falso dentro da aba Perfil: avatar e nome já estão no topo da página,
  /// então a seção mostra só "Publicações" e a grade.
  final bool showHeader;
  final CreatorProfileRepository repository;
  @override
  State<CreatorProfileSection> createState() => _CreatorProfileSectionState();
}

class _CreatorProfileSectionState extends State<CreatorProfileSection> {
  CreatorProfile? _profile;
  List<CreatorShort> _shorts = [];
  String? _cursor;
  bool _loading = true;
  bool _failed = false;
  bool _following = false;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CreatorProfileSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _failed = false;
      _profile = null;
      _shorts = [];
      _loadingMore = false;
      _following = false;
    });
    try {
      final result = await Future.wait<Object>([
        widget.repository.getProfile(widget.userId),
        widget.repository.getShorts(widget.userId),
      ]);
      if (!mounted || generation != _generation) return;
      final page = result[1] as CreatorShortsPage;
      setState(() {
        _profile = result[0] as CreatorProfile;
        _shorts = page.items;
        _cursor = page.nextCursor;
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _cursor == null) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.repository.getShorts(
        widget.userId,
        cursor: _cursor,
      );
      if (!mounted || generation != _generation) return;
      final ids = _shorts.map((short) => short.id).toSet();
      setState(() {
        _shorts.addAll(page.items.where((short) => ids.add(short.id)));
        _cursor = page.nextCursor;
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        _error('Não foi possível carregar mais Shorts.');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_following || _profile == null) return;
    final generation = _generation;
    setState(() => _following = true);
    try {
      final profile = await widget.repository.setFollowing(
        widget.userId,
        !_profile!.isFollowing,
      );
      if (mounted && generation == _generation) {
        setState(() => _profile = profile);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        _error('Não foi possível atualizar. Tente novamente.');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _following = false);
      }
    }
  }

  void _error(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_failed) {
      // Dentro do Perfil a seção é complementar: sem o endpoint (ainda não
      // implantado em produção, 18/11) ou sem rede, some em vez de mostrar
      // erro. A página de criador mantém o erro com "Tentar novamente".
      if (!widget.showHeader) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Publicações',
              style: TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Não foi possível carregar este perfil de publicações.',
              style: TextStyle(color: Colors.white60),
            ),
            TextButton(onPressed: _load, child: const Text('Tentar novamente')),
          ],
        ),
      );
    }
    final profile = _profile!;
    final avatar = profile.avatarUrl;
    if (!widget.showHeader) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const ValueKey('profile-publications-title'),
            onTap: () =>
                context.push('${CreatorProfilePage.routeName}/${profile.id}'),
            child: const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Publicações',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          _shortsGrid(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GestureDetector(
              onTap: widget.embedded
                  ? () => context.push(
                      '${CreatorProfilePage.routeName}/${profile.id}',
                    )
                  : null,
              child: CircleAvatar(
                radius: 30,
                backgroundColor: const Color(0xFF24272B),
                foregroundImage: avatar == null || avatar.isEmpty
                    ? null
                    : (avatar.startsWith('asset:')
                              ? AssetImage(avatar.substring(6))
                              : NetworkImage(avatar))
                          as ImageProvider?,
                child: Text(
                  nameInitials(profile.name),
                  style: const TextStyle(color: Colors.white, fontSize: 22),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${profile.followers} seguidores · ${profile.shortsCount} Shorts',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!profile.isSelf)
          FilledButton.tonal(
            onPressed: _following ? null : _toggleFollow,
            child: Text(
              _following
                  ? 'Aguarde…'
                  : profile.isFollowing
                  ? 'Seguindo'
                  : 'Seguir',
            ),
          ),
        if (widget.embedded)
          TextButton(
            onPressed: () =>
                context.push('${CreatorProfilePage.routeName}/${profile.id}'),
            child: const Text('Ver meu perfil público'),
          ),
        const SizedBox(height: 12),
        Text(
          profile.isSelf ? 'Meus Shorts' : 'Shorts publicados',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        _shortsGrid(),
      ],
    );
  }

  Widget _shortsGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_shorts.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Text(
              'Nenhum Short publicado neste canal.',
              style: TextStyle(color: Colors.white60),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _shorts.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 2 / 3,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemBuilder: (_, index) {
              final short = _shorts[index];
              return Semantics(
                button: true,
                label: short.title,
                child: InkWell(
                  key: ValueKey('creator-short-${short.id}'),
                  onTap: () =>
                      context.push('${ShortDetailPage.routeName}/${short.id}'),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: CatalogArtwork(
                      url: short.thumbnail,
                      width: double.infinity,
                      height: double.infinity,
                      title: short.title,
                    ),
                  ),
                ),
              );
            },
          ),
        if (_cursor != null)
          Center(
            child: TextButton(
              onPressed: _loadingMore ? null : _loadMore,
              child: Text(
                _loadingMore ? 'Carregando…' : 'Carregar mais Shorts',
              ),
            ),
          ),
        const SizedBox(height: 28),
      ],
    );
  }
}
