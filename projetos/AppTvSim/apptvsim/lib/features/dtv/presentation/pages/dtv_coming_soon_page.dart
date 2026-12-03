import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/dtv_partners_carousel.dart';

/// Porta de entrada do DTV enquanto o catálogo oficial de parceiros não está
/// disponível.
class DtvComingSoonPage extends StatefulWidget {
  const DtvComingSoonPage({super.key});

  static const routeName = '/dtv';

  @override
  State<DtvComingSoonPage> createState() => _DtvComingSoonPageState();
}

class _DtvComingSoonPageState extends State<DtvComingSoonPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _sceneOpacity;
  late final Animation<double> _messageOpacity;
  late final Animation<Offset> _messageSlide;
  bool _motionPreferenceApplied = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
    _sceneOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0, 0.72, curve: Curves.easeOutCubic),
    );
    _messageOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
    );
    _messageSlide =
        Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
          ),
        );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_motionPreferenceApplied && MediaQuery.disableAnimationsOf(context)) {
      _motionPreferenceApplied = true;
      _entranceController.value = 1;
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050706),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _DtvBackdrop(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 650;
                final carouselHeight = _min(
                  compact ? 270.0 : 340.0,
                  constraints.maxHeight * 0.54,
                );
                final cardWidth = _min(
                  compact ? 116.0 : 136.0,
                  constraints.maxWidth * 0.34,
                );

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: FadeTransition(
                        opacity: _sceneOpacity,
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 2.2,
                            sigmaY: 2.2,
                          ),
                          child: Opacity(
                            opacity: 0.72,
                            child: DtvPartnersCarousel(
                              height: carouselHeight,
                              cardWidth: cardWidth,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const _CarouselScrim(),
                    Positioned(
                      top: 8,
                      left: 12,
                      child: FadeTransition(
                        opacity: _sceneOpacity,
                        child: _BackButton(onPressed: () => context.pop()),
                      ),
                    ),
                    Center(
                      child: FadeTransition(
                        opacity: _messageOpacity,
                        child: SlideTransition(
                          position: _messageSlide,
                          child: Semantics(
                            header: true,
                            label: 'DTV. Em breve.',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 30,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 430,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Em breve',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: compact ? 36 : 44,
                                        height: 1,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1.4,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 24,
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: compact ? 6 : 8),
                                    Text(
                                      'TV da Nova Geração',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: compact ? 15 : 17,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: compact ? 12 : 16),
                                    Text(
                                      'Novos canais, novas histórias e '
                                      'conteúdo exclusivo em um só lugar.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.76,
                                        ),
                                        fontSize: compact ? 13.5 : 15,
                                        height: 1.48,
                                        fontWeight: FontWeight.w500,
                                        shadows: const [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 18,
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
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

double _min(double a, double b) => a < b ? a : b;

class _DtvBackdrop extends StatelessWidget {
  const _DtvBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.05),
          radius: 1.05,
          colors: [Color(0xFF17352A), Color(0xFF0A1511), Color(0xFF050706)],
          stops: [0, 0.46, 1],
        ),
      ),
    );
  }
}

class _CarouselScrim extends StatelessWidget {
  const _CarouselScrim();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, 0.02),
            radius: 0.72,
            colors: [
              Colors.black.withValues(alpha: 0.66),
              Colors.black.withValues(alpha: 0.18),
              Colors.transparent,
            ],
            stops: const [0, 0.58, 1],
          ),
        ),
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: 'Voltar',
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.black.withValues(alpha: 0.34),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      icon: const Icon(Icons.arrow_back_rounded),
    );
  }
}
