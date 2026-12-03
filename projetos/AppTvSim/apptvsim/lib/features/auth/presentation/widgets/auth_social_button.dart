import 'package:flutter/material.dart';

/// Botão "continuar com Google/Apple" — compartilhado entre Login e
/// Cadastro (ambos servem como SSO de entrada e de criação de conta).
class AuthSocialButton extends StatelessWidget {
  const AuthSocialButton({
    super.key,
    required this.label,
    this.icon,
    this.iconAsset,
    required this.onPressed,
  }) : assert(icon != null || iconAsset != null, 'Informe icon ou iconAsset.');

  final String label;
  final IconData? icon;
  final String? iconAsset;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: iconAsset != null
          ? Image.asset(iconAsset!, width: 15, height: 15)
          : Icon(icon, size: 15, color: Colors.white),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(38),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}
