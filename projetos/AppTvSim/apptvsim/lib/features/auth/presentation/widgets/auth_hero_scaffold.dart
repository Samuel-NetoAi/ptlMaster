import 'package:flutter/material.dart';

import 'auth_hero_collage.dart';

/// Casco compartilhado das telas com colagem no topo (Welcome, Login,
/// Cadastro): hero + painel rolável embaixo, centralizado e com largura
/// máxima em telas grandes.
class AuthHeroScaffold extends StatelessWidget {
  const AuthHeroScaffold({
    super.key,
    required this.child,
    this.heroLeading,
    this.panelAlignment = MainAxisAlignment.end,
    this.heroShowBranding = true,
    this.heroCinematic = false,
    this.heroHeightFactor = 0.42,
    this.heroMinHeight = 300.0,
    this.heroMaxHeight = 380.0,
    this.heroFillsRemaining = false,
  });

  final Widget child;
  final Widget? heroLeading;

  /// `end` (padrão) empurra o painel pro rodapé — bom pros formulários de
  /// Login/Cadastro, que têm bastante conteúdo. A Welcome, com só os dois
  /// botões, usa `start` pra ficar coladinha no hero em vez de flutuar lá
  /// embaixo.
  final MainAxisAlignment panelAlignment;

  /// Ver [AuthHeroCollage.showBranding].
  final bool heroShowBranding;

  /// Ver [AuthHeroCollage.cinematic].
  final bool heroCinematic;

  /// Fração da altura da tela usada pela hero collage (antes do clamp).
  /// O Cadastro (4 campos + social + link) usa um valor menor que o
  /// padrão do Login — sem isso o formulário não cabe sem rolagem.
  final double heroHeightFactor;

  /// Piso do clamp da altura da hero — ver [heroHeightFactor].
  final double heroMinHeight;

  /// Teto do clamp da altura da hero — ver [heroHeightFactor]. A Welcome
  /// sobrescreve pra um valor maior, pra colagem aparecer mais e não sobrar
  /// um vão preto entre ela e o bloco de marca/CTAs.
  final double heroMaxHeight;

  /// Quando `true`, o hero vira um `Expanded` que absorve todo o espaço
  /// que sobrar depois do painel (que passa a ter altura natural, sem
  /// `SingleChildScrollView`) — ignora [heroHeightFactor]/[heroMinHeight]/
  /// [heroMaxHeight]. Usado só pela Welcome: sem campos de formulário/
  /// teclado, ela não pode depender de rolagem pra caber na tela (calcular
  /// uma altura fixa "no chute" pro hero sempre deixa um vão ou estoura
  /// dependendo do tamanho da tela). Login/Cadastro continuam no modelo
  /// antigo, que precisa da rolagem pro teclado não cobrir os campos.
  final bool heroFillsRemaining;

  @override
  Widget build(BuildContext context) {
    // Preto fosco (não o cinza-escuro padrão do tema) — pedido explícito
    // pra essas telas, igual ao ajuste já feito na Home (Issue 97).
    const backgroundColor = Colors.black;

    if (heroFillsRemaining) {
      return Scaffold(
        backgroundColor: backgroundColor,
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: AuthHeroCollage(
                  backgroundColor: backgroundColor,
                  leading: heroLeading,
                  showBranding: heroShowBranding,
                  cinematic: heroCinematic,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final heroHeight = MediaQuery.sizeOf(context).height * heroHeightFactor;

    return Scaffold(
      backgroundColor: backgroundColor,
      body: Column(
        children: [
          AuthHeroCollage(
            height: heroHeight.clamp(heroMinHeight, heroMaxHeight),
            backgroundColor: backgroundColor,
            leading: heroLeading,
            showBranding: heroShowBranding,
            cinematic: heroCinematic,
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 20).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: panelAlignment,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 440),
                              child: child,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
