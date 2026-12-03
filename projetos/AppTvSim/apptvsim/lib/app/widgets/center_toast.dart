import 'dart:async';

import 'package:flutter/material.dart';

/// Aviso curto no meio da tela (em vez da SnackBar embaixo). Some sozinho;
/// um aviso novo substitui o anterior. Com [actionLabel] (ex.: "Desfazer"),
/// o aviso fica tocável e dura mais.
void showCenterToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final hasAction = actionLabel != null && onAction != null;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _CenterToastHost.current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CenterToast(
      message: message,
      actionLabel: hasAction ? actionLabel : null,
      onAction: onAction,
      duration:
          duration ??
          (hasAction
              ? const Duration(seconds: 5)
              : const Duration(milliseconds: 2500)),
      onDone: () {
        if (_CenterToastHost.current == entry) _CenterToastHost.current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _CenterToastHost.current = entry;
  overlay.insert(entry);
}

abstract final class _CenterToastHost {
  static OverlayEntry? current;
}

class _CenterToast extends StatefulWidget {
  const _CenterToast({
    required this.message,
    required this.duration,
    required this.onDone,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_CenterToast> createState() => _CenterToastState();
}

class _CenterToastState extends State<_CenterToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    _timer?.cancel();
    if (!mounted) return;
    await _fade.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actionLabel = widget.actionLabel;
    return IgnorePointer(
      // Só o aviso com ação recebe toque; o resto da tela segue livre.
      ignoring: actionLabel == null,
      child: Center(
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: Tween(begin: 0.94, end: 1.0).animate(
              CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic),
            ),
            child: Container(
              key: const ValueKey('center-toast'),
              margin: const EdgeInsets.symmetric(horizontal: 40),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xE6141619),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    if (actionLabel != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        key: const ValueKey('center-toast-action'),
                        onPressed: () {
                          widget.onAction?.call();
                          unawaited(_close());
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.white,
                          ),
                        ),
                        child: Text(actionLabel),
                      ),
                    ],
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
