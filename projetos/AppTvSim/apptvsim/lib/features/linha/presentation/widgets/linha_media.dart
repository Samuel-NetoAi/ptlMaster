import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Avatar/mídia da Linha podem vir com o prefixo `asset:` — posts fake sem
/// CDN próprio (ver `LinhaPostSeeder`) apontando pra um asset local do
/// próprio app — ou uma URL de rede de verdade. Mesma convenção já usada
/// em `CatalogCatalog::thumbnail_url`/`avatar_url` no backend e resolvida
/// no app por `UserAvatarBadge`.
const _assetPrefix = 'asset:';

/// Avatar circular do autor de um post da Linha. `null` ou falha de
/// carregamento caem no ícone de fallback.
class LinhaAvatar extends StatelessWidget {
  const LinhaAvatar({
    super.key,
    required this.url,
    required this.radius,
    this.backgroundColor = const Color(0x14FFFFFF),
    this.iconColor = Colors.white54,
  });

  final String? url;
  final double radius;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final diameter = radius * 2;
    final iconSize = diameter * 0.5;
    final avatarUrl = url;

    Widget fallback = Icon(
      Icons.person_rounded,
      color: iconColor,
      size: iconSize,
    );

    Widget image;
    if (avatarUrl == null) {
      image = fallback;
    } else if (avatarUrl.startsWith(_assetPrefix)) {
      image = Image.asset(
        avatarUrl.substring(_assetPrefix.length),
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
      );
    } else {
      image = CachedNetworkImage(
        imageUrl: avatarUrl,
        width: diameter,
        height: diameter,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => fallback,
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: ClipOval(child: image),
    );
  }
}

/// Mídia (imagem) de um post da Linha, preenchendo o espaço disponível.
/// `errorBuilder` cobre tanto URL de rede quebrada quanto asset ausente.
class LinhaMediaImage extends StatelessWidget {
  const LinhaMediaImage({
    super.key,
    required this.url,
    required this.fallbackColor,
  });

  final String url;
  final Color fallbackColor;

  Widget _errorBuilder(BuildContext context, Object error, StackTrace? stack) {
    return ColoredBox(color: fallbackColor);
  }

  @override
  Widget build(BuildContext context) {
    if (url.startsWith(_assetPrefix)) {
      return Image.asset(
        url.substring(_assetPrefix.length),
        fit: BoxFit.cover,
        errorBuilder: _errorBuilder,
      );
    }
    return Image.network(url, fit: BoxFit.cover, errorBuilder: _errorBuilder);
  }
}

/// Envolve a mídia de um post com o gesto de "2 cliques pra curtir"
/// (padrão Instagram): sempre dispara [onDoubleTap] e mostra o coração
/// animado, mesmo se o post já estiver curtido — quem decide se isso vira
/// uma chamada de curtir de verdade é o callback (nunca descurte).
///
/// [onTap], se informado, abre o post (usado no card do feed — no viewer
/// em tela cheia não faz sentido e fica `null`).
class LinhaDoubleTapLike extends StatefulWidget {
  const LinhaDoubleTapLike({
    super.key,
    required this.child,
    required this.onDoubleTap,
    this.onTap,
  });

  final Widget child;
  final VoidCallback onDoubleTap;
  final VoidCallback? onTap;

  @override
  State<LinhaDoubleTapLike> createState() => _LinhaDoubleTapLikeState();
}

class _LinhaDoubleTapLikeState extends State<LinhaDoubleTapLike>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  late final _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.15,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 20,
    ),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 10),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 70),
  ]).animate(_controller);

  late final _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 55),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]).animate(_controller);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    widget.onDoubleTap();
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTap: _handleDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          IgnorePointer(
            child: Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Opacity(
                  opacity: _opacity.value,
                  child: Transform.scale(scale: _scale.value, child: child),
                ),
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Colors.white,
                  size: 96,
                  shadows: [Shadow(color: Colors.black38, blurRadius: 16)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
