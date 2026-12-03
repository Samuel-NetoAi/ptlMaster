import 'dart:async';

import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/services/search_history_storage.dart';
import '../../../../app/services/voice_search_controller.dart';
import '../../data/models/content_card.dart';
import '../../data/tv_sim_search_catalog_source.dart';
import '../../domain/search_catalog_source.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/catalog_widgets.dart';
import 'content_detail_page.dart';
import '../../../shorts/presentation/pages/short_detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    this.autofocus = true,
    this.initialQuery,
    this.searchOverride,
    this.catalogSource = tvSimSearchCatalogSource,
    this.showTopBar = true,
    required this.onDtvTap,
  });

  static const routeName = '/search';

  static String location({String? initialQuery}) {
    final query = initialQuery?.trim();
    return Uri(
      path: routeName,
      queryParameters: query == null || query.isEmpty ? null : {'q': query},
    ).toString();
  }

  final bool autofocus;
  final String? initialQuery;

  /// Dublê opcional para testes de interface. Em produção, a busca continua
  /// vindo do [CatalogRepository] escopado pelo canal selecionado.
  final Future<List<ContentCard>> Function(String query)? searchOverride;

  final SearchCatalogSource catalogSource;
  final bool showTopBar;

  /// Abre a porta de entrada do DTV (rota própria, empilhada).
  final VoidCallback onDtvTap;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _controller;
  Timer? _debounce;

  /// Grava a busca digitada quando o usuário para de digitar, sem precisar
  /// confirmar no teclado nem abrir um resultado.
  Timer? _historyTimer;
  String? _pendingHistory;
  String? _lastSavedHistory;
  static const _historyDelay = Duration(milliseconds: 1200);
  int _searchGeneration = 0;

  bool _isLoading = false;
  String? _searchError;
  String _query = '';
  List<ContentCard> _results = const [];
  List<String> _recentSearches = const [];
  List<ContentCard> _suggestedItems = const [];
  List<ContentCard> _popularItems = const [];
  List<ContentCard> _recentlyAdded = const [];
  bool _isDiscoveryLoading = true;

  @override
  void initState() {
    super.initState();
    final initialQuery = widget.initialQuery?.trim() ?? '';
    _controller = TextEditingController(text: initialQuery);
    _query = initialQuery;
    _loadRecentSearches();
    _loadDiscovery();
    if (initialQuery.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_runSearch(initialQuery));
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    // Saiu da tela antes do prazo: a busca feita vale do mesmo jeito.
    _historyTimer?.cancel();
    final pending = _pendingHistory;
    if (pending != null) unawaited(_saveHistory(pending, updateUi: false));
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    final recent = await SearchHistoryStorage.instance.getRecentSearches(
      scope: widget.catalogSource.id,
    );
    if (!mounted) return;
    setState(() => _recentSearches = recent);
  }

  Future<void> _loadDiscovery() async {
    final results = await Future.wait([
      widget.catalogSource.getSuggestions(),
      widget.catalogSource.getPopular(),
      widget.catalogSource.getRecentlyAdded(),
    ]);

    if (!mounted) return;
    setState(() {
      _suggestedItems = results[0].take(10).toList();
      _popularItems = results[1].take(10).toList();
      _recentlyAdded = results[2];
      _isDiscoveryLoading = false;
    });
  }

  /// Termos da mesma digitação ("jer" → "jerusa", ou apagando de volta)
  /// substituem um ao outro em vez de encher o histórico.
  String? _replacedBy(String query) {
    final last = _lastSavedHistory?.toLowerCase();
    final current = query.toLowerCase();
    if (last == null || last == current) return null;
    return current.startsWith(last) || last.startsWith(current)
        ? _lastSavedHistory
        : null;
  }

  Future<void> _saveHistory(String query, {bool updateUi = true}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _historyTimer?.cancel();
    _pendingHistory = null;
    final replaces = _replacedBy(trimmed);
    _lastSavedHistory = trimmed;
    await SearchHistoryStorage.instance.saveSearch(
      trimmed,
      scope: widget.catalogSource.id,
      replaces: replaces,
    );
    if (!updateUi || !mounted) return;
    final recent = await SearchHistoryStorage.instance.getRecentSearches(
      scope: widget.catalogSource.id,
    );
    if (!mounted) return;
    setState(() => _recentSearches = recent);
  }

  void _scheduleHistory(String query) {
    _historyTimer?.cancel();
    if (query.trim().length < 2) {
      _pendingHistory = null;
      return;
    }
    _pendingHistory = query;
    _historyTimer = Timer(_historyDelay, () => _saveHistory(query));
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _historyTimer?.cancel();
    _pendingHistory = null;
    _searchGeneration++;
    final trimmed = value.trim();

    setState(() {
      _query = value;
      _isLoading = trimmed.isNotEmpty;
      _searchError = null;
      _results = const [];
      if (trimmed.isEmpty) {
        _isLoading = false;
        _searchError = null;
        _results = const [];
      }
    });

    if (trimmed.isEmpty) return;

    _debounce = Timer(const Duration(milliseconds: 350), () {
      _runSearch(trimmed);
    });
  }

  Future<void> _submitSearch(String value) async {
    _debounce?.cancel();
    _searchGeneration++;
    final trimmed = value.trim();

    setState(() {
      _query = value;
      if (trimmed.isEmpty) {
        _isLoading = false;
        _searchError = null;
        _results = const [];
      }
    });

    if (trimmed.isEmpty) return;
    await _runSearch(trimmed, saveToHistory: true);
  }

  Future<void> _runSearch(String query, {bool saveToHistory = false}) async {
    if (!mounted) return;
    final generation = ++_searchGeneration;
    setState(() {
      _isLoading = true;
      _searchError = null;
    });

    late final List<ContentCard> results;
    try {
      results =
          await (widget.searchOverride?.call(query) ??
              widget.catalogSource.search(query));
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _isLoading = false;
        _searchError =
            'Não foi possível buscar agora. Verifique sua conexão e tente novamente.';
      });
      return;
    }
    if (!mounted || generation != _searchGeneration) return;
    setState(() {
      _isLoading = false;
      _results = results;
    });
    if (saveToHistory) {
      await _saveHistory(query);
    } else {
      // Pesquisar já conta: grava quando a digitação assenta.
      _scheduleHistory(query);
    }
  }

  void _applyRecentSearch(String query) {
    _controller.text = query;
    _controller.selection = TextSelection.collapsed(offset: query.length);
    _onQueryChanged(query);
  }

  Future<void> _openContent(ContentCard card) async {
    final query = _controller.text.trim();
    if (query.isNotEmpty) await _saveHistory(query);
    if (!mounted) return;
    if (!widget.catalogSource.supportsContentNavigation) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Os detalhes estarão disponíveis quando este catálogo for publicado.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    context.push(
      '${card.type == 'short' ? ShortDetailPage.routeName : ContentDetailPage.routeName}/${card.id}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = _groupResults(_results);
    final trimmed = _query.trim();

    return Scaffold(
      key: const ValueKey('canonical-search-surface'),
      // Fixo no tema escuro canônico, independente da identidade do canal —
      // mesmo princípio da Home, bottom bar e topbar.
      backgroundColor: AppChromeColors.background(context),
      // top:false — a tarja preta do AppTopBar precisa sangrar por baixo da
      // status bar; o próprio AppTopBar compensa o inset internamente.
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showTopBar) AppTopBar(onDtvTap: widget.onDtvTap),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: _SearchField(
                controller: _controller,
                autofocus: widget.autofocus,
                onChanged: _onQueryChanged,
                onSubmitted: _submitSearch,
                onClear: () => _onQueryChanged(''),
              ),
            ),
            Expanded(
              child: _buildBody(
                context,
                theme,
                trimmed: trimmed,
                grouped: grouped,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme, {
    required String trimmed,
    required Map<String, List<ContentCard>> grouped,
  }) {
    if (trimmed.isEmpty) {
      return _RecentSearchesView(
        recentSearches: _recentSearches,
        suggestedItems: _suggestedItems,
        popularItems: _popularItems,
        recentlyAdded: _recentlyAdded,
        isDiscoveryLoading: _isDiscoveryLoading,
        onTapSearch: _applyRecentSearch,
        onClear: () async {
          await SearchHistoryStorage.instance.clear(
            scope: widget.catalogSource.id,
          );
          if (!mounted) return;
          setState(() => _recentSearches = const []);
        },
        onTapContent: _openContent,
      );
    }

    if (_isLoading) {
      final isDark = theme.brightness == Brightness.dark;
      return ListView(
        key: const ValueKey('search-carousel-loading'),
        padding: const EdgeInsets.only(top: 14, bottom: 96),
        children: [
          for (var row = 0; row < 2; row++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SkeletonBox(
                width: 160,
                height: 20,
                borderRadius: 4,
                dark: isDark,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 174,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: 4,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, _) => SkeletonBox(
                  width: 116,
                  height: 174,
                  borderRadius: 8,
                  dark: isDark,
                ),
              ),
            ),
            const SizedBox(height: 26),
          ],
        ],
      );
    }

    if (_searchError != null) {
      return _SearchFailureState(
        message: _searchError!,
        onRetry: () => _runSearch(trimmed),
      );
    }

    if (_results.isEmpty) {
      return _SearchEmptyState(query: trimmed);
    }

    return ListView(
      key: const ValueKey('search-results-carousels'),
      padding: const EdgeInsets.only(top: 14, bottom: 96),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Resultados para "$trimmed"',
            // Fixo no tema escuro canônico, independente da identidade do canal;
            // segue o mesmo princípio da Home, bottom bar e topbar.
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 18,
              color: AppChromeColors.foreground(context),
            ),
          ),
        ),
        const SizedBox(height: 18),
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _SearchSectionHeader(title: entry.key),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 174,
            child: ListView.separated(
              key: ValueKey('search-carousel-${entry.key}-$trimmed'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: entry.value.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final card = entry.value[index];
                return Semantics(
                  button: true,
                  label: card.title,
                  child: SizedBox(
                    width: 116,
                    child: Material(
                      color: const Color(0xFF181818),
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('search-result-${card.id}'),
                        onTap: () => _openContent(card),
                        child: CatalogArtwork(
                          url: card.thumbnailUrl,
                          width: 116,
                          height: 174,
                          title: card.title,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 26),
        ],
      ],
    );
  }

  Map<String, List<ContentCard>> _groupResults(List<ContentCard> items) {
    final grouped = <String, List<ContentCard>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.typeLabel, () => []).add(item);
    }
    return grouped;
  }
}

// ─── Campo de busca ─────────────────────────────────────────────────────────

class _SearchField extends StatefulWidget {
  const _SearchField({
    required this.controller,
    required this.autofocus,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool autofocus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  /// Chamado quando o botão de limpar é tocado (o controller já vem limpo).
  final VoidCallback onClear;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  bool _isListening = false;

  Future<void> _toggleVoiceSearch() async {
    if (_isListening) {
      await VoiceSearchController.instance.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    final started = await VoiceSearchController.instance.start(
      onResult: (text, isFinal) {
        if (!mounted) return;
        widget.controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        if (isFinal) {
          widget.onSubmitted(text);
        } else {
          widget.onChanged(text);
        }
      },
      onDone: () {
        if (mounted) setState(() => _isListening = false);
      },
    );

    if (!mounted) return;
    if (!started) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Busca por voz indisponível — verifique a permissão de microfone.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() => _isListening = true);
  }

  @override
  Widget build(BuildContext context) {
    final foreground = AppChromeColors.foreground(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        return SizedBox(
          height: 52,
          child: TextField(
            controller: widget.controller,
            autofocus: widget.autofocus,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            textInputAction: TextInputAction.search,
            style: TextStyle(
              color: foreground,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: _isListening ? 'Ouvindo…' : 'Busque séries e filmes…',
              hintStyle: TextStyle(
                color: foreground.withValues(alpha: 0.58),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              filled: true,
              fillColor: foreground.withValues(alpha: 0.14),
              prefixIconConstraints: const BoxConstraints.tightFor(width: 48),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 23,
                color: foreground.withValues(alpha: 0.72),
              ),
              suffixIconConstraints: const BoxConstraints(minWidth: 48),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (value.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Limpar busca',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: foreground.withValues(alpha: 0.66),
                      ),
                      onPressed: () {
                        widget.controller.clear();
                        widget.onClear();
                      },
                    ),
                  IconButton(
                    key: const ValueKey('search-voice-toggle'),
                    tooltip: _isListening
                        ? 'Parar busca por voz'
                        : 'Buscar por voz',
                    icon: Icon(
                      _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      size: 23,
                      color: _isListening
                          ? Theme.of(context).colorScheme.primary
                          : foreground.withValues(alpha: 0.72),
                    ),
                    onPressed: _toggleVoiceSearch,
                  ),
                ],
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.2,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({required this.card, required this.onTap});

  final ContentCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = AppChromeColors.foreground(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final artworkWidth = (constraints.maxWidth * 0.38).clamp(88.0, 144.0);
        return InkWell(
          key: ValueKey('search-result-${card.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: CatalogArtwork(
                    url: card.landscapeUrl,
                    width: artworkWidth,
                    height: artworkWidth * 9 / 16,
                    title: card.title,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: foreground,
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        switch (card.type) {
                          'series' => 'Série',
                          'miniseries' => 'Minissérie',
                          'movie' => 'Filme',
                          'doc' => 'Documentário',
                          'short' => 'Short',
                          _ => card.typeLabel,
                        },
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: foreground.withValues(alpha: 0.62),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: IconButton(
                    key: ValueKey('search-details-${card.id}'),
                    tooltip: 'Ver detalhes de ${card.title}',
                    onPressed: onTap,
                    icon: Icon(
                      Icons.chevron_right_rounded,
                      size: 24,
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RecentSearchesView extends StatelessWidget {
  const _RecentSearchesView({
    required this.recentSearches,
    required this.suggestedItems,
    required this.popularItems,
    required this.recentlyAdded,
    required this.isDiscoveryLoading,
    required this.onTapSearch,
    required this.onClear,
    required this.onTapContent,
  });

  final List<String> recentSearches;
  final List<ContentCard> suggestedItems;
  final List<ContentCard> popularItems;
  final List<ContentCard> recentlyAdded;
  final bool isDiscoveryLoading;
  final ValueChanged<String> onTapSearch;
  final VoidCallback onClear;
  final ValueChanged<ContentCard> onTapContent;

  @override
  Widget build(BuildContext context) {
    final discoveryItems = <ContentCard>[];
    final seenIds = <String>{};
    for (final item in [...popularItems, ...suggestedItems]) {
      if (seenIds.add(item.id)) discoveryItems.add(item);
      if (discoveryItems.length == 10) break;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
      children: [
        // Publicados no último mês; sem novidade, a seção some.
        if (recentlyAdded.isNotEmpty) ...[
          const _SearchSectionHeader(
            key: ValueKey('search-recently-added'),
            title: 'Títulos adicionados recentemente',
          ),
          const SizedBox(height: 12),
          _RecentlyAddedShelf(items: recentlyAdded, onTap: onTapContent),
        ],
        if (recentSearches.isNotEmpty) ...[
          if (recentlyAdded.isNotEmpty) const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: _SearchSectionHeader(title: 'Buscas recentes'),
              ),
              TextButton(
                onPressed: onClear,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(fontSize: 13),
                ),
                child: const Text('Limpar'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final query in recentSearches)
                _SearchChip(
                  onTap: () => onTapSearch(query),
                  label: query,
                  icon: Icons.history_rounded,
                ),
            ],
          ),
        ],
        if (recentlyAdded.isNotEmpty || recentSearches.isNotEmpty)
          const SizedBox(height: 24),
        const _SearchSectionHeader(title: 'Programas recomendados'),
        const SizedBox(height: 16),
        if (isDiscoveryLoading)
          const _DiscoveryListSkeleton()
        else
          _DiscoveryContentList(items: discoveryItems, onTap: onTapContent),
      ],
    );
  }
}

/// Capas verticais dos títulos publicados no último mês.
class _RecentlyAddedShelf extends StatelessWidget {
  const _RecentlyAddedShelf({required this.items, required this.onTap});

  final List<ContentCard> items;
  final ValueChanged<ContentCard> onTap;

  static const _width = 112.0;
  static const _height = 168.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = items[index];
          return Semantics(
            button: true,
            label: item.title,
            child: InkWell(
              key: ValueKey('search-recently-added-${item.id}'),
              onTap: () => onTap(item),
              borderRadius: BorderRadius.circular(8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CatalogArtwork(
                  url: item.thumbnailUrl,
                  width: _width,
                  height: _height,
                  title: item.title,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SearchSectionHeader extends StatelessWidget {
  const _SearchSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      // Fixo no tema escuro canônico, independente da identidade do canal;
      // segue o mesmo princípio da Home, bottom bar e topbar.
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.12,
        fontWeight: FontWeight.w800,
        color: AppChromeColors.foreground(context),
      ),
    );
  }
}

class _DiscoveryContentList extends StatelessWidget {
  const _DiscoveryContentList({required this.items, required this.onTap});

  final List<ContentCard> items;
  final ValueChanged<ContentCard> onTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        'Nenhum conteúdo disponível no momento.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppChromeColors.foreground(context).withValues(alpha: 0.6),
          fontSize: 13.5,
        ),
      );
    }

    return Column(
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _SearchResultTile(card: item, onTap: () => onTap(item)),
          ),
      ],
    );
  }
}

/// Chip compacto usado somente no histórico de buscas.
class _SearchChip extends StatelessWidget {
  const _SearchChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppChromeColors.background(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppChromeColors.foreground(context).withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: AppChromeColors.foreground(context)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppChromeColors.foreground(context),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiscoveryListSkeleton extends StatelessWidget {
  const _DiscoveryListSkeleton();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        for (var index = 0; index < 6; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                SkeletonBox(
                  width: 132,
                  height: 74,
                  borderRadius: 6,
                  dark: isDark,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: SkeletonBox(height: 18, borderRadius: 4, dark: isDark),
                ),
                const SizedBox(width: 16),
                SkeletonBox(
                  width: 38,
                  height: 38,
                  borderRadius: 19,
                  dark: isDark,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SearchEmptyState extends StatelessWidget {
  const _SearchEmptyState({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, size: 36),
            const SizedBox(height: 12),
            Text(
              'Nenhum resultado encontrado',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 6),
            Text(
              'Não encontramos conteúdos para "$query".',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchFailureState extends StatelessWidget {
  const _SearchFailureState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 38,
              color: AppChromeColors.foreground(context).withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }
}
