import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Dados visuais de um parceiro exibido no anel do DTV.
///
/// Enquanto os parceiros oficiais não chegam, [demoDtvPartners] preenche a
/// vitrine com marcas fictícias. Depois, basta trocar a lista e informar
/// [logoAsset] para usar os logos reais sem alterar o carrossel.
class DtvPartner {
  const DtvPartner({
    required this.name,
    required this.tagline,
    required this.icon,
    required this.colors,
    this.logoAsset,
  });

  final String name;
  final String tagline;
  final IconData icon;
  final List<Color> colors;
  final String? logoAsset;
}

const demoDtvPartners = <DtvPartner>[
  DtvPartner(
    name: 'NOVA',
    tagline: 'ENTRETENIMENTO',
    icon: Icons.auto_awesome_rounded,
    colors: [Color(0xFF12233A), Color(0xFF246B72)],
  ),
  DtvPartner(
    name: 'AURA',
    tagline: 'CULTURA',
    icon: Icons.blur_on_rounded,
    colors: [Color(0xFF321D56), Color(0xFF8152B4)],
  ),
  DtvPartner(
    name: 'PULSO',
    tagline: 'MÚSICA',
    icon: Icons.graphic_eq_rounded,
    colors: [Color(0xFF371A29), Color(0xFFB93F68)],
  ),
  DtvPartner(
    name: 'ÓRBITA',
    tagline: 'CIÊNCIA',
    icon: Icons.public_rounded,
    colors: [Color(0xFF102642), Color(0xFF1D75A9)],
  ),
  DtvPartner(
    name: 'VIVA',
    tagline: 'LIFESTYLE',
    icon: Icons.spa_rounded,
    colors: [Color(0xFF12372D), Color(0xFF2F936E)],
  ),
  DtvPartner(
    name: 'NEXO',
    tagline: 'TECNOLOGIA',
    icon: Icons.hub_rounded,
    colors: [Color(0xFF26243E), Color(0xFF4F63A7)],
  ),
  DtvPartner(
    name: 'CENA',
    tagline: 'CINEMA',
    icon: Icons.movie_filter_rounded,
    colors: [Color(0xFF3A2518), Color(0xFFC16B2F)],
  ),
  DtvPartner(
    name: 'ECO',
    tagline: 'NATUREZA',
    icon: Icons.eco_rounded,
    colors: [Color(0xFF173324), Color(0xFF4B8E51)],
  ),
  DtvPartner(
    name: 'ATLAS',
    tagline: 'VIAGEM',
    icon: Icons.explore_rounded,
    colors: [Color(0xFF15303A), Color(0xFF39929E)],
  ),
  DtvPartner(
    name: 'UNO',
    tagline: 'NOTÍCIAS',
    icon: Icons.language_rounded,
    colors: [Color(0xFF352126), Color(0xFF9D4B4D)],
  ),
];

/// Anel contínuo de cards em perspectiva inspirado no carrossel CSS usado
/// como referência para o DTV.
class DtvPartnersCarousel extends StatefulWidget {
  const DtvPartnersCarousel({
    super.key,
    this.partners = demoDtvPartners,
    this.height = 300,
    this.cardWidth = 132,
  });

  final List<DtvPartner> partners;
  final double height;
  final double cardWidth;

  @override
  State<DtvPartnersCarousel> createState() => _DtvPartnersCarouselState();
}

class _DtvPartnersCarouselState extends State<DtvPartnersCarousel>
    with SingleTickerProviderStateMixin {
  static const _period = Duration(seconds: 32);
  static const _reducedMotionPeriod = Duration(seconds: 128);

  late final AnimationController _controller;
  bool _speedAdjusted = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _period)..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_speedAdjusted && MediaQuery.disableAnimationsOf(context)) {
      _speedAdjusted = true;
      final progress = _controller.value;
      _controller
        ..duration = _reducedMotionPeriod
        ..stop()
        ..value = progress
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.partners.length < 3) return const SizedBox.shrink();

    final baseAngle = (2 * math.pi) / widget.partners.length;
    final radius = (0.5 * widget.cardWidth + 8) / math.tan(0.5 * baseAngle);
    final cardHeight = widget.cardWidth / 0.69;

    return ExcludeSemantics(
      child: ShaderMask(
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0, 0.12, 0.88, 1],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: SizedBox(
          width: double.infinity,
          height: widget.height,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final spin = _controller.value * 2 * math.pi;
              final visibleCards = <_PositionedPartner>[];

              for (var i = 0; i < widget.partners.length; i++) {
                final angle = i * baseAngle + spin;
                final facing = math.cos(angle);

                // Equivalente ao backface-visibility: hidden da referência.
                if (facing > 0) {
                  visibleCards.add(
                    _PositionedPartner(
                      partner: widget.partners[i],
                      angle: angle,
                      facing: facing,
                    ),
                  );
                }
              }

              // O centro do arco fica mais distante da câmera. Desenhá-lo
              // primeiro mantém a sobreposição dos cards fisicamente correta.
              visibleCards.sort((a, b) => b.facing.compareTo(a.facing));

              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (final item in visibleCards)
                    Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.00165)
                        ..rotateY(item.angle)
                        ..translateByDouble(0, 0, -radius, 1),
                      child: Opacity(
                        opacity: 0.42 + (item.facing * 0.58),
                        child: _PartnerCard(
                          partner: item.partner,
                          width: widget.cardWidth,
                          height: cardHeight,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PositionedPartner {
  const _PositionedPartner({
    required this.partner,
    required this.angle,
    required this.facing,
  });

  final DtvPartner partner;
  final double angle;
  final double facing;
}

class _PartnerCard extends StatelessWidget {
  const _PartnerCard({
    required this.partner,
    required this.width,
    required this.height,
  });

  final DtvPartner partner;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: partner.colors,
        ),
        borderRadius: BorderRadius.circular(width * 0.14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: partner.colors.last.withValues(alpha: 0.32),
            blurRadius: 28,
            spreadRadius: -8,
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -width * 0.22,
            right: -width * 0.28,
            child: Container(
              width: width,
              height: width,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
          ),
          Positioned(
            left: width * 0.14,
            right: width * 0.14,
            top: height * 0.2,
            child: partner.logoAsset == null
                ? Icon(
                    partner.icon,
                    color: Colors.white.withValues(alpha: 0.95),
                    size: width * 0.35,
                  )
                : Image.asset(
                    partner.logoAsset!,
                    height: width * 0.35,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
          ),
          Positioned(
            left: width * 0.12,
            right: width * 0.12,
            bottom: height * 0.13,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  partner.name,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: width * 0.16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: width * 0.012,
                  ),
                ),
                SizedBox(height: height * 0.015),
                Text(
                  partner.tagline,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.66),
                    fontSize: width * 0.057,
                    fontWeight: FontWeight.w700,
                    letterSpacing: width * 0.008,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
