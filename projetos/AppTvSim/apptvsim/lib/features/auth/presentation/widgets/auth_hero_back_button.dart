import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Seta de voltar sobreposta ao carrossel de destaques (topo esquerdo),
/// usada por Login e Cadastro. Fundo escuro translúcido — sem ele, o
/// contorno branco fino da seta some contra pôsteres claros/coloridos.
class AuthHeroBackButton extends StatelessWidget {
  const AuthHeroBackButton({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? () => context.pop() : null,
      tooltip: 'Voltar',
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(),
      ),
      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
    );
  }
}
