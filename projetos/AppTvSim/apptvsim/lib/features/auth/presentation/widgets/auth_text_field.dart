import 'package:flutter/material.dart';

/// Campo de texto compacto para as telas de auth (login/registro).
///
/// Label sempre flutuando acima (nunca dentro da linha) e traço embaixo, no
/// lugar da caixa preenchida/arredondada do tema global — referência visual
/// HBO Max. Só a geometria é sobrescrita, as cores continuam vindo do tema.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    this.helperText,
    this.obscureText = false,
    this.onToggleObscure,
    this.keyboardType,
    this.enabled = true,
    this.onSubmitted,
    this.autofocus = false,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String? helperText;
  final bool obscureText;
  final VoidCallback? onToggleObscure;
  final TextInputType? keyboardType;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final underline = UnderlineInputBorder(
      borderSide: BorderSide(color: cs.outline, width: 1.2),
    );

    return TextField(
      controller: controller,
      autofillHints: autofillHints,
      obscureText: obscureText,
      enabled: enabled,
      keyboardType: keyboardType,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      style: TextStyle(color: cs.onSurface, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        floatingLabelStyle: TextStyle(
          color: cs.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        helperText: helperText,
        helperMaxLines: 2,
        helperStyle: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        isDense: true,
        contentPadding: const EdgeInsets.only(top: 10, bottom: 10),
        filled: false,
        border: underline,
        enabledBorder: underline,
        focusedBorder: underline.copyWith(
          borderSide: BorderSide(color: cs.primary, width: 1.6),
        ),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                onPressed: onToggleObscure,
                tooltip: obscureText ? 'Mostrar senha' : 'Ocultar senha',
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: cs.outlineVariant,
                  size: 20,
                ),
              ),
      ),
    );
  }
}
