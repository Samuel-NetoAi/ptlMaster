import 'package:flutter/material.dart';

/// Botão primário dos formulários de autenticação: mostra um spinner no
/// lugar do texto (e se desabilita) enquanto [loading] é `true`.
class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.loading,
    required this.onPressed,
    this.backgroundColor,
    this.foregroundColor,
    this.borderRadius,
    this.height = 54,
    this.side,
  });

  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  /// Sobrescreve o estilo padrão (pill verde do tema) — usado pelo login,
  /// que segue a referência visual de HBO Max/Netflix com CTA claro.
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? borderRadius;
  final double height;

  /// Borda sutil — usada pelos botões escuros da Welcome, que precisam de
  /// um contorno fraco pra se destacar do fundo preto por trás.
  final BorderSide? side;

  @override
  Widget build(BuildContext context) {
    final spinnerColor = foregroundColor ?? Colors.white;
    final shapeRadius = borderRadius == null
        ? const BorderRadius.all(Radius.circular(999))
        : BorderRadius.circular(borderRadius!);

    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        minimumSize: Size.fromHeight(height),
        shape: RoundedRectangleBorder(
          borderRadius: shapeRadius,
          side: side ?? BorderSide.none,
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      child: loading
          ? SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation(spinnerColor),
              ),
            )
          : Text(label),
    );
  }
}
