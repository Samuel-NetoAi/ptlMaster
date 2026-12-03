import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Barra de progresso com um brilho que percorre continuamente o trecho
/// preenchido. É o padrão visual compartilhado entre programas ao vivo e
/// conteúdos que o usuário ainda está assistindo.
class AnimatedProgressBar extends StatefulWidget {
  const AnimatedProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.backgroundColor = const Color(0x1AFFFFFF),
  });

  final double value;
  final Color color;
  final Color backgroundColor;

  @override
  State<AnimatedProgressBar> createState() => _AnimatedProgressBarState();
}

class _AnimatedProgressBarState extends State<AnimatedProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(0.5),
      child: SizedBox(
        height: 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: widget.backgroundColor),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: ClipRect(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const bandWidth = 18.0;
                    final width = constraints.maxWidth;
                    return AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final dx = ui.lerpDouble(
                          -bandWidth,
                          width,
                          _controller.value,
                        )!;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    widget.color,
                                    Color.lerp(
                                      widget.color,
                                      Colors.black,
                                      0.16,
                                    )!,
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: dx,
                              top: 0,
                              bottom: 0,
                              width: bandWidth,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      widget.color.withValues(alpha: 0),
                                      Colors.white.withValues(alpha: 0.6),
                                      widget.color.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
