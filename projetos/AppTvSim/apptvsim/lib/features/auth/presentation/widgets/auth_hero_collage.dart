import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Colagem de destaques do catálogo no topo, esmaecendo até a cor de fundo
/// do app — mesma linguagem visual das telas de entrada de HBO Max/Netflix.
/// Compartilhada entre Welcome, Login e Cadastro (via [AuthHeroScaffold]).
class AuthHeroCollage extends StatefulWidget {
  const AuthHeroCollage({
    super.key,
    this.height,
    required this.backgroundColor,
    this.leading,
    this.showBranding = true,
    this.cinematic = false,
  });

  /// `null` quando o hero é filho de um `Expanded` (ver
  /// `AuthHeroScaffold.heroFillsRemaining`) — nesse caso a altura já vem
  /// imposta (tight) pelo pai, um `SizedBox` explícito só atrapalharia.
  final double? height;
  final Color backgroundColor;

  /// Renderizado no canto superior esquerdo (ex.: botão de voltar do
  /// Cadastro). `null` na Welcome/Login, que não têm rota anterior no fluxo.
  final Widget? leading;

  /// A Welcome monta o próprio logo/headline (maior, mais abaixo, fora da
  /// colagem) — então desliga o logo pequeno colado na base do hero.
  final bool showBranding;

  /// Quando ativo, transforma a colagem estática em duas camadas de capas
  /// com entrada escalonada, perspectiva e paralaxe sutil.
  final bool cinematic;

  @override
  State<AuthHeroCollage> createState() => _AuthHeroCollageState();
}

class _AuthHeroCollageState extends State<AuthHeroCollage>
    with TickerProviderStateMixin {
  static const _frontPosters = <String>[
    'assets/images/Capas-02.png',
    'assets/images/Capas-04.png',
    'assets/images/V2/capas-03.png',
    'assets/images/V2/capas-02.png',
    'assets/images/Capas-06.png',
  ];

  static const _backPosters = <String>[
    'assets/images/V2/capas-01.png',
    'assets/images/Capas-03.png',
    'assets/images/V2/capas-04.png',
    'assets/images/Capas-01.png',
    'assets/images/V2/capas-06.png',
  ];

  static const _allPosters = <String>{..._frontPosters, ..._backPosters};

  late final AnimationController _entranceController;
  late final AnimationController _ambientController;

  Offset _pointerMotion = Offset.zero;
  bool _dragging = false;
  bool _assetsReady = false;
  bool _motionDisabled = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.cinematic) {
      _entranceController.value = 1;
      _ambientController.stop();
      return;
    }

    final shouldDisableMotion = MediaQuery.disableAnimationsOf(context);
    if (_motionDisabled != shouldDisableMotion) {
      _motionDisabled = shouldDisableMotion;
      _syncMotionState();
    }

    if (!_assetsReady) {
      _prepareAssets();
    } else {
      _syncMotionState();
    }
  }

  Future<void> _prepareAssets() async {
    _assetsReady = true;
    await Future.wait(
      _allPosters.map((path) => precacheImage(AssetImage(path), context)),
    );
    if (!mounted) return;
    _syncMotionState();
  }

  void _syncMotionState() {
    if (_motionDisabled) {
      _entranceController
        ..stop()
        ..value = 1;
      _ambientController
        ..stop()
        ..value = 0.5;
      return;
    }
    if (!_assetsReady) return;
    if (_entranceController.value == 0) {
      _entranceController.forward();
    }
    if (!_ambientController.isAnimating) {
      _ambientController.repeat(reverse: true);
    }
  }

  void _updatePointer(DragUpdateDetails details) {
    if (_motionDisabled) return;
    final size = context.size;
    if (size == null || size.isEmpty) return;
    setState(() {
      _dragging = true;
      _pointerMotion = Offset(
        ((details.localPosition.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
        ((details.localPosition.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
      );
    });
  }

  void _releasePointer([DragEndDetails? _]) {
    if (_motionDisabled) return;
    setState(() {
      _dragging = false;
      _pointerMotion = Offset.zero;
    });
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!widget.cinematic) {
      return _buildStaticHero(theme);
    }

    final stack = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanUpdate: _updatePointer,
      onPanEnd: _releasePointer,
      onPanCancel: _releasePointer,
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(end: _pointerMotion),
        duration: Duration(milliseconds: _dragging ? 90 : 650),
        curve: _dragging ? Curves.easeOut : Curves.easeOutCubic,
        builder: (context, pointer, _) {
          return AnimatedBuilder(
            animation: Listenable.merge([
              _entranceController,
              _ambientController,
            ]),
            builder: (context, _) {
              final ambient = _ambientController.value;
              final ambientWave = math.sin(ambient * math.pi * 2);
              final ambientLift = math.cos(ambient * math.pi * 2);
              final motion = _motionDisabled
                  ? Offset.zero
                  : Offset(
                      pointer.dx + ambientWave * 0.16,
                      pointer.dy + ambientLift * 0.08,
                    );

              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.hardEdge,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.backgroundColor,
                      gradient: const RadialGradient(
                        center: Alignment(0.15, -0.55),
                        radius: 1.15,
                        colors: [
                          Color(0xFF12362B),
                          Color(0xFF06110D),
                          Colors.black,
                        ],
                        stops: [0, 0.48, 1],
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0011)
                          ..rotateX(-motion.dy * 0.022)
                          ..rotateY(motion.dx * 0.032)
                          ..scaleByDouble(1.08, 1.08, 1.08, 1),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _PosterRail(
                              posters: _backPosters,
                              top: -70,
                              left: -52,
                              cardWidth: 106,
                              cardHeight: 148,
                              gap: 8,
                              depth: 0.42,
                              motion: motion,
                              entrance: _entranceController.value,
                              baseRotation: -0.055,
                              riseFromBottom: false,
                            ),
                            _PosterRail(
                              posters: _frontPosters,
                              top: 85,
                              left: -28,
                              cardWidth: 116,
                              cardHeight: 162,
                              gap: 9,
                              depth: 0.9,
                              motion: motion,
                              entrance: _entranceController.value,
                              baseRotation: 0.04,
                              riseFromBottom: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: -100,
                    bottom: -80,
                    left:
                        -220 +
                        (ambient * (MediaQuery.sizeOf(context).width + 360)),
                    width: 145,
                    child: IgnorePointer(
                      child: Transform.rotate(
                        angle: -0.22,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                const Color(0xFF19D79B).withValues(alpha: 0.1),
                                Colors.white.withValues(alpha: 0.12),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.62),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.08),
                          widget.backgroundColor.withValues(alpha: 0.92),
                          widget.backgroundColor,
                        ],
                        stops: const [0, 0.17, 0.58, 0.9, 1],
                      ),
                    ),
                  ),
                  if (widget.showBranding)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 4,
                      child: _AnimatedBranding(
                        theme: theme,
                        entrance: _entranceController.value,
                        ambientWave: ambientWave,
                      ),
                    ),
                  if (widget.leading != null)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: SafeArea(child: widget.leading!),
                    ),
                ],
              );
            },
          );
        },
      ),
    );

    if (widget.height == null) return stack;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: stack,
    );
  }

  Widget _buildStaticHero(ThemeData theme) {
    final stack = Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/images/Capas-01.png',
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.4),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.55),
                Colors.transparent,
                Colors.transparent,
                widget.backgroundColor,
              ],
              stops: const [0, 0.14, 0.7, 0.94],
            ),
          ),
        ),
        if (widget.leading != null)
          Positioned(top: 0, left: 0, child: SafeArea(child: widget.leading!)),
        if (widget.showBranding)
          Positioned(
            left: 0,
            right: 0,
            bottom: 4,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/app_icon-removebg.png',
                  width: 160,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 8),
                Text(
                  'A Nova TV da Internet',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    if (widget.height == null) return stack;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: stack,
    );
  }
}

class _PosterRail extends StatelessWidget {
  const _PosterRail({
    required this.posters,
    required this.top,
    required this.left,
    required this.cardWidth,
    required this.cardHeight,
    required this.gap,
    required this.depth,
    required this.motion,
    required this.entrance,
    required this.baseRotation,
    required this.riseFromBottom,
  });

  final List<String> posters;
  final double top;
  final double left;
  final double cardWidth;
  final double cardHeight;
  final double gap;
  final double depth;
  final Offset motion;
  final double entrance;
  final double baseRotation;
  final bool riseFromBottom;

  @override
  Widget build(BuildContext context) {
    final railProgress = Curves.easeOutCubic.transform(
      ((entrance - (depth < 0.5 ? 0 : 0.12)) / 0.88).clamp(0.0, 1.0),
    );

    return Positioned(
      top: top + motion.dy * 8 * depth,
      left:
          left +
          motion.dx * 14 * depth +
          (1 - railProgress) * (riseFromBottom ? 44 : -44),
      height: cardHeight + 36,
      child: Transform.rotate(
        angle: baseRotation + motion.dx * 0.012 * depth,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < posters.length; index++) ...[
              _PosterCard(
                asset: posters[index],
                width: cardWidth,
                height: cardHeight,
                depth: depth,
                index: index,
                entrance: entrance,
                motion: motion,
              ),
              if (index != posters.length - 1) SizedBox(width: gap),
            ],
          ],
        ),
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({
    required this.asset,
    required this.width,
    required this.height,
    required this.depth,
    required this.index,
    required this.entrance,
    required this.motion,
  });

  final String asset;
  final double width;
  final double height;
  final double depth;
  final int index;
  final double entrance;
  final Offset motion;

  @override
  Widget build(BuildContext context) {
    final start = (0.05 + index * 0.055 + (depth > 0.5 ? 0.08 : 0)).clamp(
      0.0,
      0.58,
    );
    final progress = Curves.easeOutBack.transform(
      ((entrance - start) / (1 - start)).clamp(0.0, 1.0),
    );
    final baseTilt = (index.isEven ? -1 : 1) * 0.012;

    return Opacity(
      opacity: ((progress - 0.05) / 0.95).clamp(0.0, 1.0),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0014)
          ..translateByDouble(
            motion.dx * (index.isEven ? 2.5 : -1.5) * depth,
            (1 - progress) * (depth > 0.5 ? 55 : -42),
            0,
            1,
          )
          ..rotateY(-motion.dx * 0.025 * depth)
          ..rotateX(motion.dy * 0.018 * depth)
          ..rotateZ(baseTilt)
          ..scaleByDouble(
            0.88 + progress * 0.12,
            0.88 + progress * 0.12,
            0.88 + progress * 0.12,
            1,
          ),
        child: RepaintBoundary(
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.7,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.72),
                  blurRadius: 16,
                  spreadRadius: 1,
                  offset: const Offset(0, 8),
                ),
                if (depth > 0.5)
                  BoxShadow(
                    color: const Color(0xFF19D79B).withValues(alpha: 0.08),
                    blurRadius: 18,
                  ),
              ],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.08),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.12),
                ],
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(asset, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}

class _AnimatedBranding extends StatelessWidget {
  const _AnimatedBranding({
    required this.theme,
    required this.entrance,
    required this.ambientWave,
  });

  final ThemeData theme;
  final double entrance;
  final double ambientWave;

  @override
  Widget build(BuildContext context) {
    final progress = Curves.easeOutBack.transform(
      ((entrance - 0.48) / 0.52).clamp(0.0, 1.0),
    );
    final glowOpacity = (0.11 + (ambientWave + 1) * 0.025).clamp(0.0, 1.0);

    return Opacity(
      opacity: progress.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, (1 - progress) * 22),
        child: Transform.scale(
          scale: 0.88 + progress * 0.12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(
                        0xFF19D79B,
                      ).withValues(alpha: glowOpacity),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/images/app_icon-removebg.png',
                  width: 160,
                  fit: BoxFit.contain,
                  semanticLabel: 'TV SIM',
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'A Nova TV da Internet',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  shadows: const [Shadow(color: Colors.black, blurRadius: 12)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
