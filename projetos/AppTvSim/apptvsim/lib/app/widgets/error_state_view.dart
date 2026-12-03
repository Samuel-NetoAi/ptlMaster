import 'package:flutter/material.dart';

/// Estado de erro padrão (ícone opcional + mensagem + botão de retry),
/// reaproveitado pelas telas que exibem "algo deu errado, tentar novamente".
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.icon,
    this.iconSize = 44,
    this.iconColor,
    this.messageStyle,
    this.spacingIconMessage = 14,
    this.spacingMessageButton = 16,
    this.onRetry,
    this.retryLabel = 'Tentar novamente',
    this.retryButtonStyle,
    this.filled = false,
    this.padding = const EdgeInsets.all(28),
  });

  /// Preset usado pelos feeds em tela cheia (Linha, Shorts): ícone de sinal
  /// fraco, texto claro translúcido e botão em pílula sobre fundo escuro.
  ErrorStateView.feed({super.key, required this.message, required this.onRetry})
    : icon = Icons.signal_wifi_off_rounded,
      iconSize = 48,
      iconColor = Colors.white.withValues(alpha: 0.32),
      messageStyle = TextStyle(
        color: Colors.white.withValues(alpha: 0.66),
        fontSize: 15,
        height: 1.5,
      ),
      spacingIconMessage = 16,
      spacingMessageButton = 24,
      retryLabel = 'Tentar novamente',
      filled = false,
      padding = const EdgeInsets.all(32),
      retryButtonStyle = TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      );

  final String message;
  final IconData? icon;
  final double iconSize;
  final Color? iconColor;
  final TextStyle? messageStyle;
  final double spacingIconMessage;
  final double spacingMessageButton;
  final VoidCallback? onRetry;
  final String retryLabel;
  final ButtonStyle? retryButtonStyle;
  final bool filled;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: iconSize,
                color: iconColor ?? theme.colorScheme.error,
              ),
              SizedBox(height: spacingIconMessage),
            ],
            Text(message, textAlign: TextAlign.center, style: messageStyle),
            if (onRetry != null) ...[
              SizedBox(height: spacingMessageButton),
              filled
                  ? ElevatedButton(
                      onPressed: onRetry,
                      style: retryButtonStyle,
                      child: Text(retryLabel),
                    )
                  : TextButton(
                      onPressed: onRetry,
                      style: retryButtonStyle,
                      child: Text(retryLabel),
                    ),
            ],
          ],
        ),
      ),
    );
  }
}
