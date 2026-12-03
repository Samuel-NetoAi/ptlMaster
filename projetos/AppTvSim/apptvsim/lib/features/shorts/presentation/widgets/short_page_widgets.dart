import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../account/presentation/widgets/creator_profile_section.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import 'package:apptvsim/app/network/api_config.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';

import '../../data/models/short_video.dart';

/// Widgets/funções que renderizam UM short em tela cheia (vídeo + rail de
/// ações + legenda + progresso) — compartilhados entre o feed vertical
/// ([ExploreTab], em `explore_tab.dart`) e a página standalone
/// (`ShortDetailPage`, aberta por link de compartilhar/App Link/Universal
/// Link). Extraído pra cá pra nenhuma das duas telas duplicar essa UI.

const _maxShortDuration = Duration(seconds: 30);

/// Até onde a barra de progresso/loop de um short vai antes de recomeçar:
/// nunca passa de [_maxShortDuration] nem do valor declarado pelo backend;
/// usa a duração nativa do vídeo quando ela é menor que a declarada (short
/// mais curto que o esperado). Função pura — usada tanto pelo listener de
/// tick de quem gerencia o [VideoPlayerController] quanto pelo
/// [ShortProgressBar] que desenha a barra de forma isolada.
Duration shortDurationLimit({
  required int declaredSeconds,
  required Duration? nativeDuration,
}) {
  // 0 = backend não informou duração → usa a duração real do HLS (até 30s).
  if (declaredSeconds <= 0) {
    if (nativeDuration != null && nativeDuration > Duration.zero) {
      return nativeDuration < _maxShortDuration
          ? nativeDuration
          : _maxShortDuration;
    }
    return _maxShortDuration;
  }

  final declared = Duration(seconds: declaredSeconds.clamp(1, 30));
  if (nativeDuration != null &&
      nativeDuration > Duration.zero &&
      nativeDuration < declared) {
    return nativeDuration;
  }
  return declared < _maxShortDuration ? declared : _maxShortDuration;
}

// ─── Short Page ───────────────────────────────────────────────────────────

class ShortPageView extends StatefulWidget {
  const ShortPageView({
    super.key,
    required this.short,
    required this.controller,
    required this.isCurrent,
    required this.initializing,
    required this.failed,
    required this.motion,
    required this.isMuted,
    required this.isFavorite,
    required this.onTap,
    required this.onVolumeTap,
    required this.onFavoriteTap,
    required this.onShareTap,
    required this.onPlayTap,
    this.onMoreTap,
  });

  final ShortVideo short;
  final VideoPlayerController? controller;
  final bool isCurrent;
  final bool initializing;
  final bool failed;
  final Animation<double> motion;
  final bool isMuted;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onVolumeTap;
  final VoidCallback onFavoriteTap;
  final VoidCallback onShareTap;
  final VoidCallback onPlayTap;

  /// Botão de segurança (interesse e denúncia); sem ele, o botão some.
  final VoidCallback? onMoreTap;

  @override
  State<ShortPageView> createState() => _ShortPageViewState();
}

class _ShortPageViewState extends State<ShortPageView>
    with SingleTickerProviderStateMixin {
  // Duplo toque estilo Instagram: dispara o favoritar/desfavoritar e faz o
  // coração pipocar no centro da tela — feedback visual imediato pro gesto,
  // independente do resultado da chamada otimista de quem gerencia o
  // favorito.
  late final AnimationController _favoriteBurstController;
  late final Animation<double> _favoriteBurstScale;
  late final Animation<double> _favoriteBurstOpacity;

  @override
  void initState() {
    super.initState();
    _favoriteBurstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _favoriteBurstScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.15,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.15,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 15,
      ),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 30),
    ]).animate(_favoriteBurstController);
    _favoriteBurstOpacity = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 75),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 25,
      ),
    ]).animate(_favoriteBurstController);
  }

  @override
  void dispose() {
    _favoriteBurstController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    widget.onFavoriteTap();
    _favoriteBurstController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Com Scaffold.extendBody, bottomInset aqui já é a altura TOTAL
    // renderizada do bottomNavigationBar (não só a safe area) — ver
    // MotionBottomBar.pillTopInset. Subtrai o respiro de cima da pílula
    // pra achar o topo real dela; os overlays ancoram a partir daí.
    final bottomNavClearance = bottomInset - MotionBottomBar.pillTopInset;
    final topScrimHeight =
        MediaQuery.paddingOf(context).top +
        ShortOverlayMetrics.headerTop +
        ShortOverlayMetrics.headerHeight +
        ShortOverlayMetrics.topFade;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Toca em qualquer ponto da tela (fora dos botões da action rail) pausa
      // ou retoma o vídeo — os ícones ficam sempre visíveis, sem overlay de
      // mostrar/esconder. Duplo toque cai em cima disso pra curtir/descurtir
      // (Flutter só distingue as duas coisas com o delay padrão de
      // kDoubleTapTimeout antes de disparar onTap).
      onTap: widget.onTap,
      onDoubleTap: _handleDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ShortVideoSurface(
            short: widget.short,
            controller: widget.controller,
            motion: widget.motion,
            failed: widget.failed,
          ),
          // Vinhetas de contraste: faixa escura no topo (abas) e uma mais
          // funda embaixo (título, legenda e botões), deixando o meio do
          // vídeo limpo.
          // Topo: um único degradê longo, sem faixa sólida. Escuro na borda,
          // ainda forte atrás das abas e se abrindo devagar até sumir — o
          // vídeo só recebe a cauda fraca da curva.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topScrimHeight,
            child: const IgnorePointer(
              child: ShortScrim(maxAlpha: 0.92, falloff: 1.5),
            ),
          ),
          const IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: 0.42,
                child: ShortScrim(
                  maxAlpha: 0.92,
                  fromBottom: true,
                  falloff: 1.4,
                ),
              ),
            ),
          ),
          if (widget.initializing)
            const Center(
              child: CircularProgressIndicator(
                color: Color(0xFF17C984),
                strokeWidth: 2.3,
              ),
            ),
          IgnorePointer(
            child: Center(
              child: AnimatedBuilder(
                animation: _favoriteBurstController,
                builder: (context, child) {
                  if (_favoriteBurstController.status ==
                      AnimationStatus.dismissed) {
                    return const SizedBox.shrink();
                  }
                  return Opacity(
                    opacity: _favoriteBurstOpacity.value.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: _favoriteBurstScale.value,
                      child: child,
                    ),
                  );
                },
                child: const Icon(
                  Icons.favorite_rounded,
                  color: Colors.white,
                  size: 110,
                  shadows: [
                    Shadow(
                      blurRadius: 24,
                      color: Color(0x99000000),
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: bottomNavClearance + 40,
            child: ShortActionRail(
              short: widget.short,
              motion: widget.motion,
              isMuted: widget.isMuted,
              isFavorite: widget.isFavorite,
              onVolumeTap: widget.onVolumeTap,
              onFavoriteTap: widget.onFavoriteTap,
              onShareTap: widget.onShareTap,
              onPlayTap: widget.onPlayTap,
              onMoreTap: widget.onMoreTap,
            ),
          ),
          Positioned(
            left: 13,
            right: 78,
            bottom: bottomNavClearance + 28,
            child: ShortCaption(short: widget.short),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: bottomNavClearance + 8,
            child: ShortProgressBar(
              controller: widget.controller,
              declaredDurationSeconds: widget.short.durationSeconds,
              motion: widget.motion,
              isCurrent: widget.isCurrent,
            ),
          ),
        ],
      ),
    );
  }
}

/// Barra de progresso que escuta o [controller] diretamente via
/// [AnimatedBuilder] — evita que quem hospeda o short precise dar setState()
/// a cada tick de posição do vídeo só pra atualizar a barra. Antes de
/// inicializar, usa [motion] (shimmer) como fallback.
class ShortProgressBar extends StatelessWidget {
  const ShortProgressBar({
    super.key,
    required this.controller,
    required this.declaredDurationSeconds,
    required this.motion,
    required this.isCurrent,
  });

  final VideoPlayerController? controller;
  final int declaredDurationSeconds;
  final Animation<double> motion;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    if (controller == null || !controller.value.isInitialized) {
      final fallbackTotal = shortDurationLimit(
        declaredSeconds: declaredDurationSeconds,
        nativeDuration: null,
      );
      return AnimatedBuilder(
        animation: motion,
        builder: (context, _) =>
            _row(isCurrent ? motion.value : 0, Duration.zero, fallbackTotal),
      );
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final limit = shortDurationLimit(
          declaredSeconds: declaredDurationSeconds,
          nativeDuration: controller.value.duration,
        );
        final position = controller.value.position;
        final value = limit <= Duration.zero
            ? 0.0
            : (position.inMilliseconds / limit.inMilliseconds).clamp(0.0, 1.0);
        final clampedPosition = position > limit ? limit : position;
        return _row(value, clampedPosition, limit);
      },
    );
  }

  Widget _row(double value, Duration position, Duration total) {
    return Row(
      children: [
        Expanded(child: _bar(value)),
        const SizedBox(width: 8),
        Text(
          '${_formatDuration(position)} / ${_formatDuration(total)}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            shadows: [
              Shadow(
                blurRadius: 4,
                color: Color(0xAA000000),
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bar(double value) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        minHeight: 3,
        value: value,
        backgroundColor: Colors.white.withValues(alpha: 0.26),
        color: Colors.white,
      ),
    );
  }
}

String _formatDuration(Duration duration) {
  final seconds = duration.inSeconds.clamp(0, 999);
  final minutes = seconds ~/ 60;
  final remainingSeconds = seconds % 60;
  return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
}

class ShortVideoSurface extends StatelessWidget {
  const ShortVideoSurface({
    super.key,
    required this.short,
    required this.controller,
    required this.motion,
    required this.failed,
  });

  final ShortVideo short;
  final VideoPlayerController? controller;
  final Animation<double> motion;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final video = controller;
    if (!failed && video != null && video.value.isInitialized) {
      final size = video.value.size;
      final source = size.width > 0 && size.height > 0
          ? size
          : const Size(9, 16);
      // Size the texture in viewport coordinates instead of drawing a
      // source-resolution texture through FittedBox's paint transform.
      // Clip its cover overflow to this page and isolate texture repainting.
      return ClipRect(
        key: const ValueKey('short-video-viewport'),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = math.max(
              constraints.maxWidth / source.width,
              constraints.maxHeight / source.height,
            );
            final width = source.width * scale;
            final height = source.height * scale;
            return OverflowBox(
              alignment: Alignment.center,
              minWidth: width,
              maxWidth: width,
              minHeight: height,
              maxHeight: height,
              child: RepaintBoundary(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: VideoPlayer(video),
                ),
              ),
            );
          },
        ),
      );
    }

    return AnimatedBuilder(
      animation: motion,
      builder: (context, child) {
        final t = math.sin(motion.value * math.pi * 2);
        return Transform.scale(
          scale: 1.035 + (t * 0.012),
          child: Transform.translate(
            offset: Offset(t * -8, t * -5),
            child: child,
          ),
        );
      },
      child: ShortPoster(short: short),
    );
  }
}

class ShortPoster extends StatelessWidget {
  const ShortPoster({super.key, required this.short});

  final ShortVideo short;

  @override
  Widget build(BuildContext context) {
    final thumbnail = short.thumbnailUrl;
    if (thumbnail == null || thumbnail.isEmpty) {
      return ShortUnavailablePoster(short: short);
    }

    // Mesmo prefixo "asset:" tratado em CatalogArtwork — conteúdo de amostra
    // local reaproveita as artes do catálogo (sem thumbnail própria ainda).
    if (thumbnail.startsWith('asset:')) {
      return Image.asset(
        thumbnail.substring(6),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => ShortUnavailablePoster(short: short),
      );
    }

    return Image.network(
      thumbnail,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => ShortUnavailablePoster(short: short),
    );
  }
}

class ShortUnavailablePoster extends StatelessWidget {
  const ShortUnavailablePoster({super.key, required this.short});

  final ShortVideo short;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111316),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.play_circle_outline_rounded,
            color: Colors.white.withValues(alpha: 0.22),
            size: 64,
          ),
          const SizedBox(height: 14),
          Text(
            short.title ?? 'TV Sim',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.38),
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class ShortActionRail extends StatelessWidget {
  const ShortActionRail({
    super.key,
    required this.short,
    required this.motion,
    required this.isMuted,
    required this.isFavorite,
    required this.onVolumeTap,
    required this.onFavoriteTap,
    required this.onShareTap,
    required this.onPlayTap,
    this.onMoreTap,
  });

  final ShortVideo short;
  final Animation<double> motion;
  final bool isMuted;
  final bool isFavorite;
  final VoidCallback onVolumeTap;
  final VoidCallback onFavoriteTap;
  final VoidCallback onShareTap;
  final VoidCallback onPlayTap;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context) {
    final onMoreTap = this.onMoreTap;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShortAction(
          icon: isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          label: isMuted ? 'Ativar som' : 'Sem som',
          onTap: onVolumeTap,
        ),
        const SizedBox(height: 16),
        AnimatedBuilder(
          animation: motion,
          builder: (context, child) {
            final t = math.sin(motion.value * math.pi * 6);
            return Transform.scale(scale: 1.0 + (t * 0.06), child: child);
          },
          child: ShortAction(
            icon: isFavorite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            label: isFavorite ? 'Favoritado' : 'Favoritar',
            color: isFavorite ? const Color(0xFFFF5169) : Colors.white,
            onTap: onFavoriteTap,
          ),
        ),
        const SizedBox(height: 16),
        ShortAction(
          icon: Icons.share_rounded,
          label: 'Enviar',
          onTap: onShareTap,
        ),
        if (onMoreTap != null) ...[
          const SizedBox(height: 16),
          ShortAction(
            key: const ValueKey('short-safety-button'),
            icon: Icons.more_horiz_rounded,
            label: 'Mais opções',
            onTap: onMoreTap,
          ),
        ],
        const SizedBox(height: 16),
        _ShortPlayButton(short: short, onTap: onPlayTap),
      ],
    );
  }
}

class ShortCaption extends StatelessWidget {
  const ShortCaption({super.key, required this.short});

  final ShortVideo short;

  @override
  Widget build(BuildContext context) {
    final creator = shortCreator(short);
    final title = short.title?.trim().isNotEmpty == true
        ? short.title!.trim()
        : 'Te Conto Uai';
    // Texto vem direto do campo "Sinopse / Descrição" preenchido no
    // Organizar do admin (AdminShortsController::synopsis) — sem fallback
    // sintético pro título, senão duplica o título embaixo dele mesmo.
    final description = short.synopsis?.trim();
    final hasDescription = description != null && description.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          key: ValueKey('short-creator-${short.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: short.creatorProfileId == null
              ? null
              : () => context.push(
                  '${CreatorProfilePage.routeName}/${short.creatorProfileId}',
                ),
          child: Text(
            creator,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              shadows: [
                Shadow(
                  blurRadius: 6,
                  color: Color(0xAA000000),
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w900,
            shadows: [
              Shadow(
                blurRadius: 6,
                color: Color(0xAA000000),
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
        if (hasDescription) ...[
          const SizedBox(height: 3),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w500,
              shadows: [
                Shadow(
                  blurRadius: 6,
                  color: Color(0xAA000000),
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.music_note_rounded, color: Colors.white, size: 14),
            const SizedBox(width: 6),
            // Cada short é um arquivo de vídeo próprio, sem faixa de áudio
            // separada nem biblioteca de sons — o "original" é sempre o
            // áudio embutido no vídeo deste criador, daí creditar @creator
            // em vez de repetir o título (que já aparece acima).
            Expanded(
              child: Text(
                'Som original · $creator',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  shadows: const [
                    Shadow(
                      blurRadius: 4,
                      color: Color(0xAA000000),
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Compartilha um short pela share sheet nativa (WhatsApp/Instagram/SMS
/// etc.) — link aponta pro domínio já em produção sob nosso controle
/// (`ApiConfig.shortsPublicHost`), que serve tanto a página de fallback
/// (crawler de preview/sem app instalado) quanto o App Link/Universal Link
/// que abre direto aqui dentro quando o app está instalado. Se a share
/// sheet falhar (plataforma sem suporte, exceção), cai pra copiar o link no
/// clipboard — mesma UX de antes, agora só como rede de segurança.
Future<void> shareShort(BuildContext context, ShortVideo short) async {
  final title = short.title?.trim().isNotEmpty == true
      ? short.title!.trim()
      : 'Short TV Sim';
  final url = ApiConfig.shortShareUrl(short.id);
  final text = '$title\n$url';

  try {
    await SharePlus.instance.share(ShareParams(text: text));
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Link do short copiado.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Theme.of(context).colorScheme.surface,
          duration: const Duration(seconds: 2),
        ),
      );
  }
}

String shortCreator(ShortVideo short) {
  final creator = short.creator?.trim();
  if (creator != null && creator.isNotEmpty) {
    return creator.startsWith('@') ? creator.substring(1) : creator;
  }
  return 'tvsim.shorts';
}

String formatShortCount(int value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1).replaceAll('.', ',')} mi';
  }
  if (value >= 10000) {
    return '${(value / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil';
  }
  if (value >= 1000) {
    final raw = value.toString();
    return '${raw.substring(0, raw.length - 3)}.${raw.substring(raw.length - 3)}';
  }
  return value.toString();
}

/// Botão "Play" do rail — a logo/miniatura do conteúdo relacionado ao short
/// (ver `ShortRelatedContent`), não um ícone de reproduzir; ao tocar, leva
/// pro conteúdo completo. Sem conteúdo relacionado vinculado, cai num ícone
/// neutro e quem chama decide o que fazer com o toque (ver `onPlayTap`).
class _ShortPlayButton extends StatelessWidget {
  const _ShortPlayButton({required this.short, required this.onTap});

  final ShortVideo short;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final thumbnail = short.relatedContent?.thumbnailUrl;
    final hasThumbnail = thumbnail != null && thumbnail.isNotEmpty;

    return Semantics(
      button: true,
      label: short.relatedContent != null
          ? 'Abrir ${short.relatedContent!.title}'
          : 'Assistir conteúdo relacionado',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.72),
            border: Border.all(color: Colors.white, width: 1.4),
            image: hasThumbnail
                ? DecorationImage(
                    image: NetworkImage(thumbnail),
                    fit: BoxFit.cover,
                  )
                : null,
          ),
          child: hasThumbnail
              ? null
              : const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: ChannelLayoutTokens.actionIconSize,
                ),
        ),
      ),
    );
  }
}

class ShortAction extends StatelessWidget {
  const ShortAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 54,
          height: 54,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // Fundo preto para destacar o ícone sobre qualquer vídeo.
                color: Colors.black.withValues(alpha: 0.72),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.8,
                ),
              ),
              child: Icon(
                icon,
                color: color,
                size: ChannelLayoutTokens.actionIconSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Medidas do cabeçalho sobre o vídeo (abas do Explorar), compartilhadas
/// com a vinheta do topo para ela terminar exatamente onde ele termina.
abstract final class ShortOverlayMetrics {
  /// Distância do cabeçalho até o fim da barra de status.
  static const headerTop = 4.0;
  static const headerHeight = 32.0;

  /// Quanto o degradê do topo se estende abaixo do cabeçalho até sumir.
  static const topFade = 150.0;
}

/// Vinheta escura "de verdade": o preto não cai em linha reta (isso deixa
/// uma borda visível onde o degradê termina), e sim por uma curva suave
/// (cosseno), forte junto à borda da tela e sumindo devagar, sem emenda.
class ShortScrim extends StatelessWidget {
  const ShortScrim({
    super.key,
    required this.maxAlpha,
    this.fromBottom = false,
    this.hold = 0,
    this.falloff = 1,
  });

  final double maxAlpha;
  final bool fromBottom;

  /// Fração da faixa (a partir da borda) que fica no preto máximo antes de
  /// começar a clarear — é o que dá o contraste firme atrás das abas.
  final double hold;

  /// Expoente da queda: acima de 1 escurece forte perto da borda e deixa
  /// uma cauda longa e fraca — o escuro chega devagar ao conteúdo.
  final double falloff;

  static const _steps = 32;

  @override
  Widget build(BuildContext context) {
    final colors = <Color>[];
    final stops = <double>[];
    for (var i = 0; i <= _steps; i++) {
      final t = i / _steps;
      // Preto cheio até `hold`; daí 1 → 0 por cosseno, com derivada zero
      // nas duas pontas: nem degrau no começo da queda, nem fim marcado.
      final fade = t <= hold ? 0.0 : (t - hold) / (1 - hold);
      final eased = math
          .pow((math.cos(math.pi * fade) + 1) / 2, falloff)
          .toDouble();
      colors.add(Colors.black.withValues(alpha: maxAlpha * eased));
      stops.add(t);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fromBottom ? Alignment.bottomCenter : Alignment.topCenter,
          end: fromBottom ? Alignment.topCenter : Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ),
      ),
    );
  }
}
