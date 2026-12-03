import 'package:apptvsim/app/channel_availability.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:apptvsim/app/theme/channel_appearance.dart';

/// Cabeçalho canônico dos canais: logo e atalhos de DTV/busca.
/// Quando [logoAsset] não é informado, a identidade vem do
/// [ChannelAppearance] ativo no tema.
///
/// [onDtvTap] abre a porta de entrada do DTV (rota própria, empilhada por
/// cima do shell) — a central de aplicativos (launcher), a mesma tela usada
/// no primeiro acesso. Aparência e conta ficam concentradas na aba Perfil.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    required this.onDtvTap,
    this.onSearchTap,
    this.logoAsset,
    this.logoFit = BoxFit.contain,
    this.useThemeBackground = false,
    this.transparentBackground = false,
    this.bottomPadding = 10,
    this.topPadding = 10,
    this.leading,
    this.trailing,
  });

  /// Antes do logo (ex.: voltar) e depois dos botões (ex.: engrenagem).
  final Widget? leading;
  final Widget? trailing;

  final VoidCallback onDtvTap;
  final VoidCallback? onSearchTap;
  final String? logoAsset;
  final BoxFit logoFit;
  final bool useThemeBackground;
  final bool transparentBackground;
  final double bottomPadding;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance =
        theme.extension<ChannelAppearance>() ?? ChannelAppearance.tvSimBrasil;
    final resolvedLogoAsset = logoAsset ?? appearance.logoSource;
    // Os controles permanecem legíveis mesmo quando a identidade do canal
    // usa uma cor de fundo clara.
    final foreground = useThemeBackground
        ? appearance.textPrimary
        : Colors.white;
    final background = transparentBackground
        ? Colors.transparent
        : useThemeBackground
        ? appearance.background
        : Colors.black;
    // A SafeArea da página ignora o topo de propósito: o fundo (inclusive
    // quando transparente) precisa sangrar por baixo da status bar/notch.
    // Compensamos aqui, empurrando só logo e ícones para baixo do inset.
    final topInset = MediaQuery.paddingOf(context).top;
    return Container(
      key: const ValueKey('app-top-bar'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        ChannelLayoutTokens.contentHorizontalPadding,
        topInset + topPadding,
        ChannelLayoutTokens.contentHorizontalPadding,
        bottomPadding,
      ),
      color: background,
      child: IconTheme(
        data: IconThemeData(color: foreground),
        child: Row(
          children: [
            ?leading,
            Expanded(
              child: SizedBox(
                height: ChannelLayoutTokens.headerLogoRowHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    key: const ValueKey('app-top-bar-logo-frame'),
                    width: ChannelLayoutTokens.headerLogoMaxWidth,
                    height: ChannelLayoutTokens.headerLogoMaxHeight,
                    child: _ChannelLogo(
                      source: resolvedLogoAsset,
                      key: ValueKey('app-top-bar-logo-$resolvedLogoAsset'),
                      fit: logoFit,
                    ),
                  ),
                ),
              ),
            ),
            if (ChannelAvailability.partnerSelectionEnabled)
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  onPressed: onDtvTap,
                  tooltip: 'DTV',
                  color: foreground,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: foreground.withValues(alpha: 0.1),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const CircleBorder(),
                  ),
                  icon: const DtvNetworkIcon(size: 24),
                ),
              ),
            if (onSearchTap != null) ...[
              const SizedBox(width: 6),
              _TopBarSearchButton(
                foreground: foreground,
                onPressed: onSearchTap!,
              ),
            ],
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _TopBarSearchButton extends StatelessWidget {
  const _TopBarSearchButton({
    required this.foreground,
    required this.onPressed,
  });

  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: TextButton.icon(
        key: const ValueKey('home-search-button'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: foreground.withValues(alpha: 0.65),
          backgroundColor: foreground.withValues(alpha: 0.12),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const StadiumBorder(),
        ),
        icon: const Icon(Icons.search_rounded, size: 20),
        label: const Text(
          'Busca',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _ChannelLogo extends StatelessWidget {
  const _ChannelLogo({super.key, required this.source, required this.fit});

  final String source;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (source.startsWith('http://') || source.startsWith('https://')) {
      return Image.network(
        source,
        fit: fit,
        alignment: Alignment.centerLeft,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      );
    }
    final assetPath = source.startsWith('asset:')
        ? source.substring(6)
        : source;
    return Image.asset(assetPath, fit: fit, alignment: Alignment.centerLeft);
  }
}

/// Ícone de "grade" (porta de entrada do DTV): 3 quadrados arredondados e 1
/// losango (quadrado rotacionado 45°) no canto inferior direito, sem linha
/// alguma os conectando.
class DtvNetworkIcon extends StatelessWidget {
  const DtvNetworkIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? Colors.white;
    final gap = size * 0.08;
    final square = (size - gap) / 2;
    final radius = BorderRadius.circular(size * 0.07);

    Widget shape({bool diamond = false}) {
      final side = diamond ? square / math.sqrt2 : square;
      final box = Container(
        width: side,
        height: side,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: color, width: 1.8),
        ),
      );
      return SizedBox(
        width: square,
        height: square,
        child: Center(
          child: diamond
              ? Transform.rotate(angle: math.pi / 4, child: box)
              : box,
        ),
      );
    }

    return SizedBox.square(
      dimension: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [shape(), shape()],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [shape(), shape(diamond: true)],
          ),
        ],
      ),
    );
  }
}
