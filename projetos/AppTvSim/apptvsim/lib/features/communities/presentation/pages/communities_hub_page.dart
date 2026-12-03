import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:apptvsim/app/widgets/error_state_view.dart';
import 'package:apptvsim/app/widgets/initials_avatar.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/shorts/presentation/widgets/explore_section_header.dart';

import '../../data/community_repository.dart';
import '../../data/models/community.dart';
import 'community_detail_page.dart';
import 'create_community_page.dart';

/// Hub de Comunidades (Issue 107): pesquisar/listar comunidades e criar
/// uma nova. Cada resultado abre [CommunityDetailPage].
///
/// Só instanciado por [MainShellPage] — mesma aba oculta que Linha, sem
/// ícone próprio na bottom bar (ver ExploreSectionHeader).
class CommunitiesHubPage extends StatefulWidget {
  const CommunitiesHubPage({
    super.key,
    required this.active,
    required this.onTendenciaTap,
    required this.onLinhaTap,
  });

  /// Prefixo usado só pra rota de detalhe de uma comunidade
  /// (`'$routeName/$id'`) — o hub em si não tem mais rota própria, vive
  /// como aba do MainShellPage.
  static const routeName = '/communities';

  /// Se esta aba é a que está visível no momento no MainShellPage. Como as
  /// páginas ficam todas montadas de uma vez num IndexedStack, sem este
  /// gate o load inicial dispararia junto com Home/Explorar/Linha assim
  /// que o app abre, competindo pelo mesmo backend — daí o erro
  /// "Não foi possível carregar as comunidades" aparecendo do nada.
  final bool active;

  /// Troca pra aba Tendência (Explorar) — acionado pela opção "Tendência"
  /// do cabeçalho compartilhado (ExploreSectionHeader).
  final VoidCallback onTendenciaTap;

  /// Troca pra aba Linha — acionado pela opção "Linha do Tempo" do
  /// cabeçalho compartilhado.
  final VoidCallback onLinhaTap;

  @override
  State<CommunitiesHubPage> createState() => _CommunitiesHubPageState();
}

class _CommunitiesHubPageState extends State<CommunitiesHubPage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  final List<Community> _items = [];
  String? _nextCursor;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _query = '';
  bool _hasLoadedOnce = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.active) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant CommunitiesHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Só carrega ao entrar na aba pela 1a vez ou re-tenta se a carga
    // anterior falhou — evita competir com Home/Explorar/Linha pelo
    // backend logo na abertura do app, e não deixa o erro "preso" (o
    // IndexedStack mantém o state vivo, então sem isso o usuário ficava
    // vendo o mesmo erro até apertar "Tentar novamente" manualmente).
    if (!oldWidget.active &&
        widget.active &&
        (!_hasLoadedOnce || _error != null)) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || !_scrollController.hasClients) return;
    final threshold = _scrollController.position.maxScrollExtent - 400;
    if (_scrollController.position.pixels >= threshold) {
      unawaited(_loadMore());
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _query = value.trim();
      unawaited(_load());
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await CommunityRepository.instance.search(
        query: _query.isEmpty ? null : _query,
      );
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
        _error = 'Não foi possível carregar as comunidades.';
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final page = await CommunityRepository.instance.search(
        query: _query.isEmpty ? null : _query,
        cursor: _nextCursor,
      );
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

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreateCommunityPage()),
    );
    if (created == true) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // Antes vivia espremido como trailing do cabeçalho de abas, cortando
      // o rótulo "Linha do Tempo" em telas mais estreitas. Como FAB fica
      // sempre alcançável e não disputa espaço com as 3 abas.
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 90),
        child: FloatingActionButton.extended(
          onPressed: _openCreate,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Criar'),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              // top:14 — mesmo offset usado por Tendência (Positioned) e
              // Linha do Tempo, pra o cabeçalho compartilhado não pular de
              // posição ao trocar de aba.
              padding: const EdgeInsets.fromLTRB(13, 14, 13, 4),
              child: ExploreSectionHeader(
                selected: ExploreSection.comunidade,
                onSelectTendencia: widget.onTendenciaTap,
                onSelectComunidade: () {},
                onSelectLinha: widget.onLinhaTap,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: _CommunitySearchField(
                controller: _searchController,
                onChanged: _onQueryChanged,
                onClear: () => _onQueryChanged(''),
              ),
            ),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const _CommunitySkeletonList();
    }

    if (_error != null) {
      return ErrorStateView.feed(message: _error!, onRetry: _load);
    }

    if (_items.isEmpty) {
      return ErrorStateView(
        message: _query.isEmpty
            ? 'Nenhuma comunidade por aqui ainda. Que tal criar a primeira?'
            : 'Nenhuma comunidade encontrada para "$_query".',
        messageStyle: const TextStyle(color: Colors.white70),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return const _CommunitySkeletonTile();
        }
        return _CommunityListTile(
          community: _items[index],
          onTap: () => context.push(
            '${CommunitiesHubPage.routeName}/${_items[index].id}',
          ),
        );
      },
    );
  }
}

class _CommunitySkeletonList extends StatelessWidget {
  const _CommunitySkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
      itemCount: 6,
      itemBuilder: (_, _) => const _CommunitySkeletonTile(),
    );
  }
}

class _CommunitySkeletonTile extends StatelessWidget {
  const _CommunitySkeletonTile();

  @override
  Widget build(BuildContext context) {
    final availableWidth = MediaQuery.sizeOf(context).width - 112;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        height: 72,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Row(
          children: [
            const SkeletonBox(
              width: 40,
              height: 40,
              borderRadius: 20,
              dark: true,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SkeletonBox(
                    width: availableWidth * 0.58,
                    height: 13,
                    borderRadius: 5,
                    dark: true,
                  ),
                  const SizedBox(height: 7),
                  SkeletonBox(
                    width: availableWidth * 0.82,
                    height: 10,
                    borderRadius: 4,
                    dark: true,
                  ),
                  const SizedBox(height: 6),
                  SkeletonBox(
                    width: availableWidth * 0.32,
                    height: 9,
                    borderRadius: 4,
                    dark: true,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const SkeletonBox(
              width: 18,
              height: 18,
              borderRadius: 6,
              dark: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityListTile extends StatelessWidget {
  const _CommunityListTile({required this.community, required this.onTap});

  final Community community;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: Row(
              children: [
                InitialsAvatar(
                  radius: 20,
                  backgroundColor: theme.colorScheme.primary.withValues(
                    alpha: 0.18,
                  ),
                  text: community.name.isNotEmpty
                      ? community.name[0].toUpperCase()
                      : '?',
                  textStyle: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              community.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            community.isPrivate
                                ? Icons.lock_rounded
                                : Icons.public_rounded,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ],
                      ),
                      if (community.description != null &&
                          community.description!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          community.description!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${community.memberCount} membros',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.4),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo de busca compacto em pílula — mesma linguagem visual do campo de
/// busca de conteúdo (SearchPage), bem mais leve que o input padrão do
/// tema (pensado para formulários como login/cadastro).
class _CommunitySearchField extends StatelessWidget {
  const _CommunitySearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  static const _accent = Color(0xFF17C984);
  static const _fill = Color(0xFF222529);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
          ),
          decoration: InputDecoration(
            hintText: 'Buscar comunidades',
            filled: true,
            fillColor: _fill,
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 14.5,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: Colors.white70,
              size: 20,
            ),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 18,
                    ),
                    onPressed: () {
                      controller.clear();
                      onClear();
                    },
                  ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: _accent, width: 1.4),
            ),
          ),
        );
      },
    );
  }
}
