import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:cached_network_image/cached_network_image.dart';

import '../../../../app/network/api_config.dart';
import '../../../../app/channel_availability.dart';
import '../../../../app/router/app_router.dart';
import '../../../../app/widgets/initials_avatar.dart';
import '../../../canais/data/canais_repository.dart';
import '../../../canais/data/canal_store.dart';
import '../../../canais/domain/canal.dart';
import '../../../home/presentation/pages/main_shell_page.dart';
import '../../../../app/widgets/partner_interest_sheet.dart';
import '../../data/launcher_profile_store.dart';
import 'login_page.dart';

/// Porta de entrada do aplicativo, apresentada como a tela inicial de um
/// celular. Cada parceiro ocupa um ícone da grade e abre sua própria
/// experiência.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    this.isAuthenticatedOverride,
    this.knownFirstAccess = false,
    this.canaisOverride,
  });

  static const routeName = '/welcome';

  /// Permite exercitar o primeiro acesso sem alterar o singleton de
  /// autenticação. Em produção, o estado vem sempre do [AppRouter].
  final bool? isAuthenticatedOverride;

  /// O caller (SplashPage/navigateAfterAuth) já confirmou, antes de navegar
  /// pra cá, que a conta está autenticada e ainda sem nome salvo — pula a
  /// checagem assíncrona do perfil e abre direto no primeiro acesso, sem
  /// nenhum frame chamando o usuário de "Visitante" no meio do caminho.
  final bool knownFirstAccess;

  /// Permite exercitar o grid sem chamada de rede (testes). Em produção,
  /// vem sempre de [CanaisRepository.listCanais].
  final List<Canal>? canaisOverride;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  static const _pageCount = 2;
  static const _columns = 4;
  static const _launcherIconSize = 56.0;
  // Espaçamento estrutural entre as células. O respiro visual entre as linhas
  // também considera a parte vazia de cada célula e é calculado no layout.
  static const _gridSpacing = 16.0;

  final _pageController = PageController();
  int _currentPage = 0;
  String? _displayName;
  bool? _loadedProfileWasAuthenticated;
  bool _loadingProfile = true;
  bool _showFirstAccess = false;
  List<Canal>? _canais;
  bool _loadingCanais = true;
  bool _canaisFailed = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _searchActive = false;

  void _openSearch() => setState(() => _searchActive = true);

  void _closeSearch() => setState(() {
    _searchActive = false;
    _searchQuery = '';
    _searchController.clear();
  });

  bool get _isAuthenticated =>
      widget.isAuthenticatedOverride ?? AppRouter.authNotifier.isAuthenticated;

  @override
  void initState() {
    super.initState();
    AppRouter.authNotifier.addListener(_handleAuthChange);
    if (widget.knownFirstAccess) {
      _loadedProfileWasAuthenticated = _isAuthenticated;
      _loadingProfile = false;
      _showFirstAccess = true;
    } else {
      _loadProfile();
    }
    if (widget.canaisOverride != null) {
      _canais = widget.canaisOverride;
      _loadingCanais = false;
    } else {
      _loadCanais();
    }
  }

  Future<void> _loadProfile() async {
    final authenticated = _isAuthenticated;
    final name = await LauncherProfileStore.instance.getDisplayName(
      authenticated: authenticated,
    );
    if (!mounted) return;
    // A autenticação pode resolver enquanto o SharedPreferences está sendo
    // lido. Nesse caso, descarta o perfil da sessão antiga e busca o correto.
    if (authenticated != _isAuthenticated) {
      _loadProfile();
      return;
    }
    setState(() {
      _displayName = name;
      _loadedProfileWasAuthenticated = authenticated;
      _loadingProfile = false;
      _showFirstAccess = name == null;
    });
  }

  void _handleAuthChange() {
    if (!mounted || _loadingProfile) return;

    if (_loadedProfileWasAuthenticated != _isAuthenticated) {
      // Trocas login/logout sempre recarregam o perfil correspondente. Isso
      // evita manter no header o nome do visitante ou da conta anterior.
      setState(() {
        _displayName = null;
        _showFirstAccess = false;
        _loadingProfile = true;
      });
      _loadProfile();
      return;
    }

    // Não assume "primeiro acesso" direto: _displayName pode estar nulo só
    // porque o load anterior rodou antes da autenticação resolver (ex.:
    // AuthNotifier ainda checando o token). Reconsulta o LauncherProfileStore
    // pra não pedir o nome de novo de quem já tem um salvo.
    if (_displayName == null || _showFirstAccess) {
      _loadProfile();
    }
  }

  Future<void> _completeFirstAccess(String name) async {
    await LauncherProfileStore.instance.saveDisplayName(
      name,
      authenticated: _isAuthenticated,
    );
    if (!mounted) return;
    // A confirmação sempre revela o launcher em seguida. Essa ordem também é
    // mantida quando uma sessão autenticada já tinha um canal selecionado.
    setState(() {
      _displayName = name.trim();
      _showFirstAccess = false;
    });
  }

  Future<void> _loadCanais() async {
    try {
      final canais = await CanaisRepository.instance.listCanais();
      if (!mounted) return;
      setState(() {
        _canais = canais;
        _loadingCanais = false;
        _canaisFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCanais = false;
        _canaisFailed = true;
      });
    }
  }

  Future<void> _retryLoadCanais() async {
    setState(() {
      _loadingCanais = true;
      _canaisFailed = false;
    });
    await _loadCanais();
  }

  @override
  void dispose() {
    AppRouter.authNotifier.removeListener(_handleAuthChange);
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCanal(Canal canal) async {
    if (!ChannelAvailability.allows(canal.slug)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este canal ainda não está disponível.')),
      );
      return;
    }
    await CanalStore.instance.select(canal);
    if (!mounted) return;
    if (!_isAuthenticated) {
      context.push(LoginPage.routeName);
      return;
    }
    context.push(MainShellPage.routeName, extra: canal);
  }

  /// Reabre o canal que o usuário deixou selecionado da última vez
  /// ([CanalStore] persiste isso entre sessões) — mesmo destino de quando ele
  /// toca o ícone correspondente no grid. "Canais como objetos" (Fase 6)
  /// já trata todo canal de forma uniforme via [_openCanal], então não há
  /// mais um caminho separado para canal-parceiro aqui.
  Future<void> _resumeLastCanal(Canal canal) async {
    await _openCanal(canal);
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingProfile) return const _LauncherLoadingSurface();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: _showFirstAccess
          ? _FirstAccessWelcome(
              key: const ValueKey('launcher-first-access'),
              onCompleted: _completeFirstAccess,
            )
          : _buildLauncher(context),
    );
  }

  Widget _buildLauncher(BuildContext context) {
    final systemTopInset = MediaQuery.viewPaddingOf(context).top;
    final headerTopInset = systemTopInset < 22 ? 22.0 : systemTopInset;
    var channelNumber = 0;
    final lastCanal = CanalStore.instance.current;
    final apps = <_LauncherApp>[
      if (lastCanal != null)
        _LauncherApp(
          label: 'Voltar',
          semanticLabel: 'Voltar para ${lastCanal.name}',
          tileKey: const ValueKey('launcher-resume-last-canal'),
          icon: const _ResumeLastCanalIcon(),
          onTap: () => _resumeLastCanal(lastCanal),
        ),
      _LauncherApp(
        label: 'Adicionar',
        tileKey: const ValueKey('launcher-add-channel'),
        icon: const _AddAppIcon(),
        onTap: () => showAddChannelModal(context),
      ),
      // "Canais como objetos" (Fase 6): um único loop, dirigido pelo que a
      // API já devolve (GET /api/canais só lista canal com
      // featured_in_launcher=true) — substitui as duas listas hardcoded
      // (_approvedLauncherCanalSlugs/bundledPartnerLaunchers) que decidiam
      // isso no código do app.
      for (final canal in _canais ?? const <Canal>[])
        _LauncherApp(
          label: canal.name,
          icon: _CanalAppIcon(canal: canal),
          onTap: () => _openCanal(canal),
          number: ++channelNumber,
        ),
    ];
    final channelApps = apps.where((app) => app.number != null).toList();
    final query = _searchQuery.trim().toLowerCase();
    final searchResults = query.isEmpty
        ? null
        : channelApps
              .where(
                (app) =>
                    app.label.toLowerCase().contains(query) ||
                    app.number.toString() == query,
              )
              .toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBody: true,
        extendBodyBehindAppBar: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(child: _LauncherWallpaper()),
            ColoredBox(color: Colors.black.withValues(alpha: 0.4)),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: headerTopInset + 78,
              child: const ColoredBox(
                key: ValueKey('launcher-header-top-fill'),
                color: Colors.black,
              ),
            ),
            SafeArea(
              minimum: const EdgeInsets.only(top: 22, bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LauncherHeader(
                    displayName: _displayName ?? 'Visitante',
                    onSearchTap: _openSearch,
                  ),
                  if (_searchActive)
                    _LauncherSearchField(
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      onClose: _closeSearch,
                    ),
                  Expanded(
                    child: _loadingCanais
                        ? const Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : _canaisFailed
                        ? _CanaisErrorState(onRetry: _retryLoadCanais)
                        : searchResults != null
                        ? _LauncherSearchResults(
                            apps: searchResults,
                            columns: _columns,
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final rows = (constraints.maxHeight / 96)
                                  .floor()
                                  .clamp(4, 6);
                              final itemsPerPage = rows * _columns;
                              final availableWidth = constraints.maxWidth - 40;
                              final cellWidth =
                                  (availableWidth -
                                      _gridSpacing * (_columns - 1)) /
                                  _columns;
                              // A célula é mais alta que o ícone visível. Portanto,
                              // usar só _gridSpacing acima da grade deixa a primeira
                              // linha mais perto do header que as demais. Este cálculo
                              // iguala o espaço header→ícone ao espaço ícone→ícone e
                              // continua distribuindo as linhas por toda a altura.
                              final visualRowSpacing =
                                  ((constraints.maxHeight +
                                              _gridSpacing -
                                              rows * _launcherIconSize) /
                                          (rows + 1))
                                      .clamp(_gridSpacing, double.infinity)
                                      .toDouble();
                              final cellHeight =
                                  visualRowSpacing +
                                  _launcherIconSize -
                                  _gridSpacing;

                              return PageView.builder(
                                key: const ValueKey('launcher-page-view'),
                                controller: _pageController,
                                physics: const BouncingScrollPhysics(),
                                itemCount: _pageCount,
                                onPageChanged: (page) {
                                  setState(() => _currentPage = page);
                                },
                                itemBuilder: (context, page) => GridView.builder(
                                  padding: EdgeInsets.fromLTRB(
                                    20,
                                    visualRowSpacing,
                                    20,
                                    0,
                                  ),
                                  physics: const NeverScrollableScrollPhysics(),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: _columns,
                                        crossAxisSpacing: _gridSpacing,
                                        mainAxisSpacing: _gridSpacing,
                                        childAspectRatio:
                                            cellWidth / cellHeight,
                                      ),
                                  itemCount: itemsPerPage,
                                  itemBuilder: (context, slot) {
                                    if (page == 0 && slot < apps.length) {
                                      return _LauncherAppTile(
                                        app: apps[slot],
                                        index: slot,
                                        columns: _columns,
                                      );
                                    }

                                    final placeholderIndex =
                                        page * itemsPerPage +
                                        slot -
                                        apps.length;
                                    return _PartnerPlaceholderTile(
                                      index: placeholderIndex,
                                      animationIndex: slot,
                                      columns: _columns,
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                  _LauncherPageIndicator(
                    pageCount: _pageCount,
                    currentPage: _currentPage,
                  ),
                  if (MediaQuery.viewPaddingOf(context).bottom == 0)
                    Center(
                      child: Container(
                        width: 132,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LauncherLoadingSurface extends StatelessWidget {
  const _LauncherLoadingSurface();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: _LauncherWallpaper()),
          ColoredBox(color: Color(0xA6000000)),
          Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FirstAccessWelcome extends StatefulWidget {
  const _FirstAccessWelcome({super.key, required this.onCompleted});

  final Future<void> Function(String name) onCompleted;

  @override
  State<_FirstAccessWelcome> createState() => _FirstAccessWelcomeState();
}

class _FirstAccessWelcomeState extends State<_FirstAccessWelcome> {
  final _nameController = TextEditingController();
  int _stage = 1;
  bool _sequenceStarted = false;
  bool _saving = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sequenceStarted) return;
    _sequenceStarted = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _stage = 3;
      return;
    }
    _runSequence();
  }

  Future<void> _runSequence() async {
    await Future<void>.delayed(const Duration(milliseconds: 480));
    if (!mounted) return;
    setState(() => _stage = 2);

    await Future<void>.delayed(const Duration(milliseconds: 560));
    if (!mounted) return;
    setState(() => _stage = 3);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Digite como você gostaria de ser chamado.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    await widget.onCompleted(name);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.black,
      ),
      child: Scaffold(
        key: const ValueKey('first-access-welcome-screen'),
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(child: _LauncherWallpaper()),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.72),
                    const Color(0xE60A0D18),
                    Colors.black,
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'TV SIM BRASIL',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.5),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 3,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const _WelcomeWord(
                          key: ValueKey('welcome-word-bem'),
                          text: 'Bem',
                        ),
                        if (_stage >= 2)
                          const _WelcomeWord(
                            key: ValueKey('welcome-word-vindo'),
                            text: 'Vindo',
                          ),
                        const SizedBox(height: 30),
                        if (_stage >= 3)
                          TweenAnimationBuilder<double>(
                            key: const ValueKey('welcome-name-step'),
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, child) => Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, (1 - value) * 18),
                                child: child,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Como podemos chamar você?',
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  key: const ValueKey('welcome-name-field'),
                                  controller: _nameController,
                                  autofocus: true,
                                  enabled: !_saving,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _submit(),
                                  onChanged: (_) {
                                    if (_error != null) {
                                      setState(() => _error = null);
                                    }
                                  },
                                  decoration: InputDecoration(
                                    labelText: 'Seu nome',
                                    errorText: _error,
                                    prefixIcon: const Icon(
                                      Icons.person_outline_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  key: const ValueKey('welcome-name-continue'),
                                  onPressed: _saving ? null : _submit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF17131A),
                                    disabledBackgroundColor: Colors.white
                                        .withValues(alpha: 0.78),
                                    disabledForegroundColor: const Color(
                                      0xFF17131A,
                                    ),
                                    minimumSize: const Size.fromHeight(44),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    textStyle: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: _saving
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Color(0xFF17131A),
                                          ),
                                        )
                                      : const Text('Continuar'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeWord extends StatelessWidget {
  const _WelcomeWord({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 24),
          child: Transform.scale(
            alignment: Alignment.centerLeft,
            scale: 0.94 + value * 0.06,
            child: child,
          ),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 52,
          height: 1.0,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
        ),
      ),
    );
  }
}

class _LauncherHeader extends StatelessWidget {
  const _LauncherHeader({required this.displayName, required this.onSearchTap});

  final String displayName;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const ValueKey('launcher-header-band'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: BoxDecoration(
            color: Colors.black,
            border: Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Bem-vindo, $displayName',
                  key: const ValueKey('launcher-welcome-header'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('launcher-search-toggle'),
                onPressed: onSearchTap,
                tooltip: 'Buscar canal',
                icon: const Icon(Icons.search_rounded, color: Colors.white),
              ),
              const SizedBox(width: 6),
              _LauncherProfileAvatar(name: displayName),
            ],
          ),
        ),
      ],
    );
  }
}

class _LauncherProfileAvatar extends StatelessWidget {
  const _LauncherProfileAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Foto de perfil de $name',
      image: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            key: const ValueKey('launcher-profile-photo'),
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF5A7DFF), Color(0xFF7955C8)],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.52),
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Colors.black45, blurRadius: 14),
              ],
            ),
            child: Text(
              nameInitials(name),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: const Color(0xFF202431),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                color: Colors.white,
                size: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LauncherPageIndicator extends StatelessWidget {
  const _LauncherPageIndicator({
    required this.pageCount,
    required this.currentPage,
  });

  final int pageCount;
  final int currentPage;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Página ${currentPage + 1} de $pageCount',
      liveRegion: true,
      child: SizedBox(
        height: 24,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(pageCount, (index) {
            final selected = index == currentPage;
            return AnimatedContainer(
              key: ValueKey('launcher-page-indicator-$index'),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: selected ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: selected ? 0.9 : 0.32),
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _LauncherWallpaper extends StatelessWidget {
  const _LauncherWallpaper();

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: 1.15,
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: 28,
          sigmaY: 28,
          tileMode: TileMode.decal,
        ),
        child: Image.asset(
          'assets/images/Capas-03.png',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Campo de busca do launcher — filtra os canais por nome ou pelo número
/// atribuído a eles ([_LauncherApp.number]).
class _LauncherSearchField extends StatelessWidget {
  const _LauncherSearchField({
    required this.controller,
    required this.onChanged,
    required this.onClose,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: TextField(
        key: const ValueKey('launcher-search-field'),
        controller: controller,
        onChanged: onChanged,
        autofocus: true,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Buscar canal por nome ou número',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Colors.white70,
            size: 20,
          ),
          suffixIcon: IconButton(
            key: const ValueKey('launcher-search-close'),
            icon: const Icon(
              Icons.close_rounded,
              color: Colors.white70,
              size: 18,
            ),
            onPressed: onClose,
          ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.1),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// Grade simples (sem paginação) com o resultado da busca de canais.
class _LauncherSearchResults extends StatelessWidget {
  const _LauncherSearchResults({required this.apps, required this.columns});

  final List<_LauncherApp> apps;
  final int columns;

  @override
  Widget build(BuildContext context) {
    if (apps.isEmpty) {
      return Center(
        child: Text(
          'Nenhum canal encontrado.',
          key: const ValueKey('launcher-search-empty'),
          style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
        ),
      );
    }
    return GridView.builder(
      key: const ValueKey('launcher-search-results'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.78,
      ),
      itemCount: apps.length,
      itemBuilder: (context, index) =>
          _LauncherAppTile(app: apps[index], index: index, columns: columns),
    );
  }
}

class _LauncherApp {
  const _LauncherApp({
    required this.label,
    required this.icon,
    required this.onTap,
    this.number,
    this.semanticLabel,
    this.tileKey,
  });

  final String label;
  final Widget icon;
  final VoidCallback onTap;
  final String? semanticLabel;
  final Key? tileKey;

  /// Posição do canal na lista (1, 2, 3...) — deriva da ordem de exibição
  /// já existente (canal próprio primeiro, depois parceiros na ordem do
  /// registro), sem precisar de um campo novo no back-end. `null` pros
  /// itens que não são canal (ex.: "Adicionar").
  final int? number;
}

class _LauncherAppTile extends StatelessWidget {
  const _LauncherAppTile({
    required this.app,
    required this.index,
    required this.columns,
  });

  final _LauncherApp app;
  final int index;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final column = index % columns;
    final row = index ~/ columns;
    final delay = column * 90 + row * 60;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final eased = value.clamp(0, 1).toDouble();
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset((1 - eased) * -32, 0),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: (1 - eased) * 8,
                sigmaY: (1 - eased) * 8,
                tileMode: TileMode.decal,
              ),
              child: child,
            ),
          ),
        );
      },
      child: Semantics(
        key: app.tileKey,
        button: true,
        label: app.semanticLabel ?? 'Abrir ${app.label}',
        child: Material(
          color: Colors.transparent,
          child: InkResponse(
            onTap: app.onTap,
            radius: 38,
            highlightShape: BoxShape.rectangle,
            containedInkWell: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (app.number == null)
                  app.icon
                else
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      app.icon,
                      Positioned(
                        left: -4,
                        top: -4,
                        child: _LauncherChannelNumberBadge(number: app.number!),
                      ),
                    ],
                  ),
                const SizedBox(height: 6),
                Text(
                  app.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(
                        color: Colors.black87,
                        offset: Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Selo com o número do canal, no canto do ícone — mesma numeração usada na
/// busca (posição de exibição, sem campo novo no back-end).
class _LauncherChannelNumberBadge extends StatelessWidget {
  const _LauncherChannelNumberBadge({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Canal número $number',
      child: Container(
        key: const ValueKey('launcher-channel-number-badge'),
        constraints: const BoxConstraints(minWidth: 18),
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white, width: 1),
        ),
        child: Text(
          '$number',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class _PartnerPlaceholderTile extends StatelessWidget {
  const _PartnerPlaceholderTile({
    required this.index,
    required this.animationIndex,
    required this.columns,
  });

  final int index;
  final int animationIndex;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final column = animationIndex % columns;
    final row = animationIndex ~/ columns;
    final delay = column * 90 + row * 60;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final eased = value.clamp(0, 1).toDouble();
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset((1 - eased) * -32, 0),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: (1 - eased) * 8,
                sigmaY: (1 - eased) * 8,
                tileMode: TileMode.decal,
              ),
              child: child,
            ),
          ),
        );
      },
      child: Semantics(
        label: 'Espaço reservado para parceiro',
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            key: ValueKey('partner-placeholder-$index'),
            width: 56,
            height: 56,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.1),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.1),
                ],
              ),
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddAppIcon extends StatelessWidget {
  const _AddAppIcon();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
        ),
      ),
    );
  }
}

class _ResumeLastCanalIcon extends StatelessWidget {
  const _ResumeLastCanalIcon();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: Colors.white,
            size: 30,
          ),
        ),
      ),
    );
  }
}

/// Ícone de um canal, orientado 100% pelos dados de [Canal.logoUrl] — mesma
/// convenção `asset:`/URL de rede já usada em `thumbnail_url`/`banner_url`
/// de conteúdo (ver `CatalogArtwork` em `catalog_widgets.dart`). Cai no
/// círculo com a inicial do nome, tingido em [Canal.color], se a imagem
/// faltar ou falhar ao carregar.
class _CanalAppIcon extends StatelessWidget {
  const _CanalAppIcon({required this.canal});

  final Canal canal;

  @override
  Widget build(BuildContext context) {
    final tint = _parseCanalColor(canal.color);
    final url = canal.logoUrl;
    final radius = BorderRadius.circular(16);

    Widget image;
    if (url.isEmpty) {
      image = _CanalInitialFallback(canal: canal, tint: tint);
    } else if (url.startsWith('asset:')) {
      image = Image.asset(
        url.substring(6),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) =>
            _CanalInitialFallback(canal: canal, tint: tint),
      );
    } else {
      image = CachedNetworkImage(
        imageUrl: ApiConfig.resolveMediaUrl(url),
        fit: BoxFit.cover,
        placeholder: (_, _) => _CanalInitialFallback(canal: canal, tint: tint),
        errorWidget: (_, _, _) =>
            _CanalInitialFallback(canal: canal, tint: tint),
      );
    }

    return Container(
      key: ValueKey('partner-app-icon-${canal.slug}'),
      width: 56,
      height: 56,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: image,
    );
  }
}

class _CanalInitialFallback extends StatelessWidget {
  const _CanalInitialFallback({required this.canal, required this.tint});

  final Canal canal;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: tint,
      child: Center(
        child: Text(
          canal.name.isEmpty ? '?' : canal.name[0].toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

Color _parseCanalColor(String hex) {
  final normalized = hex.startsWith('#') ? hex.substring(1) : hex;
  final value = int.tryParse('FF$normalized', radix: 16);
  return value == null ? const Color(0xFF3A3F4B) : Color(value);
}

class _CanaisErrorState extends StatelessWidget {
  const _CanaisErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            color: Colors.white.withValues(alpha: 0.7),
            size: 32,
          ),
          const SizedBox(height: 12),
          Text(
            'Não foi possível carregar os canais.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }
}
