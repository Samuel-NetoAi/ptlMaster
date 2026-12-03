import 'package:flutter/material.dart';

/// Lightweight vector covers: temporary artwork, never a replacement video.
class TemporaryProgramCover extends StatelessWidget {
  const TemporaryProgramCover({
    super.key,
    required this.jerusa,
    required this.width,
    required this.height,
  });

  final bool jerusa;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final accent = jerusa ? const Color(0xFFF1B7D9) : const Color(0xFFFFDC96);
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: jerusa
                ? const [Color(0xFF5C2454), Color(0xFF170C22)]
                : const [Color(0xFF145D59), Color(0xFF062322)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Center(
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: 180,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TV SIM BRASIL',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Icon(
                      jerusa ? Icons.forum_outlined : Icons.mic_none_rounded,
                      color: accent,
                      size: 44,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      jerusa ? 'JERUSA\nDEFENDE' : 'TE CONTO\nUAI',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(width: 42, height: 4, color: accent),
                    const SizedBox(height: 12),
                    Text(
                      'CAPA PROVISÓRIA',
                      style: TextStyle(
                        color: accent,
                        fontSize: 10,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
