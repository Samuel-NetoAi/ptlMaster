import 'dart:async';
import 'dart:math' as math;

import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/player/presentation/pages/player_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/live_schedule.dart';
import '../providers/live_schedule_providers.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/motion_bottom_bar.dart';

DateTime _systemNow() => DateTime.now();

class UnpublishedLiveContent extends StatelessWidget {
  const UnpublishedLiveContent({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.live_tv_outlined,
              size: 44,
              color: AppChromeColors.foreground(context).withValues(alpha: .64),
            ),
            const SizedBox(height: 14),
            Text(
              'Programação ao vivo ainda não publicada',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppChromeColors.foreground(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Player, eventos ao vivo e guia EPG alimentados pela grade do tenant ativo.
class LiveTab extends ConsumerStatefulWidget {
  const LiveTab({
    super.key,
    required this.onDtvTap,
    this.active = false,
    this.showTopBar = true,
    this.scheduleScope = 'active-canal',
    this.clock = _systemNow,
  });

  final VoidCallback onDtvTap;
  final bool active;
  final bool showTopBar;
  final String scheduleScope;
  final DateTime Function() clock;

  @override
  ConsumerState<LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends ConsumerState<LiveTab> {
  static const horizontalPadding = 18.0;
  static const eventCardWidth = 190.0;
  static const eventImageHeight = 106.0;
  static const eventCardHeight = 168.0;
  static const epgHourWidth = 80.0;
  static const epgPxPerMinute = epgHourWidth / 60;
  static const epgNameWidth = 92.0;
  static const epgRulerHeight = 28.0;
  static const epgRowHeight = 78.0;

  Timer? _clockTimer;
  late DateTime _now;
  late final ScrollController _epgController;
  String? _selectedBlockId;

  @override
  void initState() {
    super.initState();
    _now = widget.clock();
    _epgController = ScrollController(
      initialScrollOffset: math.max(
        0,
        (_minutesOfDay(_now) - 60) * epgPxPerMinute,
      ),
    );
    _scheduleClockTick();
  }

  @override
  void didUpdateWidget(covariant LiveTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scheduleScope != widget.scheduleScope) {
      _selectedBlockId = null;
    }
    if (!oldWidget.active && widget.active) {
      setState(() => _now = widget.clock());
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _epgController.dispose();
    super.dispose();
  }

  void _scheduleClockTick() {
    _clockTimer?.cancel();
    final elapsed = _now.second * 1000 + _now.millisecond;
    _clockTimer = Timer(Duration(milliseconds: 60000 - elapsed), () {
      if (!mounted) return;
      setState(() => _now = widget.clock());
      _scheduleClockTick();
    });
  }

  void _alignEpg(List<LiveScheduleBlock> blocks) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_epgController.hasClients || blocks.isEmpty) return;
      final nowSeconds = _secondsOfDay(_now);
      final today = LiveSchedule.carbonDayOfWeek(_now);
      final currentIndex = blocks.indexWhere(
        (block) => block.dayOfWeek == today && block.containsSecond(nowSeconds),
      );
      final upcomingIndex = blocks.indexWhere(
        (block) => block.dayOfWeek == today && block.startSeconds > nowSeconds,
      );
      final anchor = currentIndex >= 0
          ? blocks[currentIndex]
          : upcomingIndex >= 0
          ? blocks[upcomingIndex]
          : blocks.first;
      final target = (anchor.startSeconds ~/ 3600) * epgHourWidth;
      _epgController.jumpTo(
        target.clamp(0.0, _epgController.position.maxScrollExtent),
      );
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(liveScheduleProvider(widget.scheduleScope));
    await ref.read(liveScheduleProvider(widget.scheduleScope).future);
  }

  void _openBlock(LiveScheduleBlock block) {
    if (block.isCommercial) return;
    final contentId = block.playbackContentId;
    if (contentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reprodução indisponível para este programa.'),
        ),
      );
      return;
    }
    final route = StringBuffer('${PlayerPage.routeName}/$contentId');
    if (block.playbackEpisodeId case final episodeId?) {
      route.write('?episodeId=${Uri.encodeQueryComponent(episodeId)}');
    }
    context.push(route.toString());
  }

  @override
  Widget build(BuildContext context) {
    final schedule = ref.watch(liveScheduleProvider(widget.scheduleScope));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomClearance = bottomInset - MotionBottomBar.pillTopInset;

    return Container(
      key: const ValueKey('canonical-live-surface'),
      color: AppChromeColors.background(context),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              if (widget.showTopBar) AppTopBar(onDtvTap: widget.onDtvTap),
              Expanded(
                child: schedule.when(
                  loading: () => const _LiveGuideLoading(),
                  error: (_, _) => _LiveScheduleError(
                    onRetry: () => ref.invalidate(
                      liveScheduleProvider(widget.scheduleScope),
                    ),
                  ),
                  data: (value) => value.isEmpty
                      ? RefreshIndicator(
                          onRefresh: _refresh,
                          child: const SingleChildScrollView(
                            physics: AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: 500,
                              child: UnpublishedLiveContent(),
                            ),
                          ),
                        )
                      : _guide(value, bottomClearance),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _guide(LiveSchedule schedule, double bottomClearance) {
    final today = schedule.forDay(LiveSchedule.carbonDayOfWeek(_now));
    final visible = today.isNotEmpty ? today : schedule.blocks;
    final events = visible.where((block) => !block.isCommercial).toList();
    final current = schedule.currentAt(_now);
    var featured =
        current ??
        events.firstWhere(
          (block) => block.startSeconds > _secondsOfDay(_now),
          orElse: () => events.isNotEmpty ? events.first : visible.first,
        );
    for (final block in events) {
      if (block.id == _selectedBlockId) featured = block;
    }

    _alignEpg(visible);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LiveHero(block: featured),
            const SizedBox(height: 20),
            const _TaperedDivider(),
            const SizedBox(height: 20),
            _EventsStrip(
              blocks: events,
              onSelected: (block) {
                setState(() => _selectedBlockId = block.id);
              },
            ),
            const SizedBox(height: 26),
            _EpgSection(
              blocks: visible,
              now: _now,
              controller: _epgController,
              onTap: _openBlock,
            ),
            SizedBox(height: bottomClearance + 24),
          ],
        ),
      ),
    );
  }

  static int _secondsOfDay(DateTime time) =>
      time.hour * 3600 + time.minute * 60 + time.second;

  static int _minutesOfDay(DateTime time) => time.hour * 60 + time.minute;
}

class _LiveHero extends StatelessWidget {
  const _LiveHero({required this.block});

  final LiveScheduleBlock block;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      key: const ValueKey('live-featured-player'),
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (block.thumbnailUrl case final image?)
            _ScheduleImage(source: image)
          else
            const ColoredBox(color: Color(0xFF151515)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x30000000),
                  Color(0x08000000),
                  Color(0xD9000000),
                ],
                stops: [0, .58, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TaperedDivider extends StatelessWidget {
  const _TaperedDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _LiveTabState.horizontalPadding,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: .75,
          child: Container(
            height: 2,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF53625D), Color(0x0053625D)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EventsStrip extends StatelessWidget {
  const _EventsStrip({required this.blocks, required this.onSelected});

  final List<LiveScheduleBlock> blocks;
  final ValueChanged<LiveScheduleBlock> onSelected;

  @override
  Widget build(BuildContext context) {
    if (blocks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: _LiveTabState.horizontalPadding,
          ),
          child: Text(
            'Eventos Ao Vivo',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          key: const ValueKey('live-events-strip'),
          height: _LiveTabState.eventCardHeight,
          child: Stack(
            children: [
              ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: _LiveTabState.horizontalPadding,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: blocks.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final block = blocks[index];
                  return _EventCard(
                    index: index,
                    block: block,
                    onTap: () => onSelected(block),
                  );
                },
              ),
              if (blocks.length > 1)
                const Positioned(
                  right: 4,
                  top: 35,
                  child: IgnorePointer(child: _CarouselArrow()),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.index,
    required this.block,
    required this.onTap,
  });

  final int index;
  final LiveScheduleBlock block;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _LiveTabState.eventCardWidth,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: _LiveTabState.eventImageHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white24),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (block.thumbnailUrl case final image?)
                    _ScheduleImage(source: image)
                  else
                    const ColoredBox(color: Color(0xFF202522)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x99000000)],
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 8,
                    top: 8,
                    child: _CircleIcon(icon: Icons.star_border_rounded),
                  ),
                  const Positioned(right: 8, top: 8, child: _LiveBadge()),
                  const Positioned(
                    left: 8,
                    bottom: 8,
                    child: _CircleIcon(icon: Icons.tv_outlined),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${index + 1} · ${block.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              block.subtitle ?? block.timeRange,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .55),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white54),
      ),
      child: Icon(icon, color: Colors.white, size: 18),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white38),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: Color(0xFF17C984),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          const Text(
            'AO VIVO',
            style: TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CarouselArrow extends StatelessWidget {
  const _CarouselArrow();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .88),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black26),
      ),
      child: const Icon(
        Icons.chevron_right_rounded,
        color: Color(0xFF25302C),
        size: 26,
      ),
    );
  }
}

class _EpgSection extends StatelessWidget {
  const _EpgSection({
    required this.blocks,
    required this.now,
    required this.controller,
    required this.onTap,
  });

  final List<LiveScheduleBlock> blocks;
  final DateTime now;
  final ScrollController controller;
  final ValueChanged<LiveScheduleBlock> onTap;

  @override
  Widget build(BuildContext context) {
    const gridWidth = 24 * _LiveTabState.epgHourWidth;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: _LiveTabState.horizontalPadding,
          ),
          child: Text(
            'Programação',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          key: const ValueKey('live-epg-grid'),
          margin: const EdgeInsets.symmetric(
            horizontal: _LiveTabState.horizontalPadding,
          ),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFF38403D))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _LiveTabState.epgNameWidth,
                child: Column(
                  children: [
                    const SizedBox(height: _LiveTabState.epgRulerHeight),
                    for (var index = 0; index < blocks.length; index++)
                      _EpgName(index: index, block: blocks[index]),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: const ValueKey('epg-ruler'),
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  physics: const ClampingScrollPhysics(),
                  child: SizedBox(
                    width: gridWidth,
                    child: Column(
                      children: [
                        const _EpgRuler(),
                        for (final block in blocks)
                          _EpgProgramRow(
                            block: block,
                            now: now,
                            onTap: () => onTap(block),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EpgName extends StatelessWidget {
  const _EpgName({required this.index, required this.block});

  final int index;
  final LiveScheduleBlock block;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4, bottom: 4),
      child: Container(
        key: ValueKey('live-epg-channel-${block.id}'),
        height: _LiveTabState.epgRowHeight - 4,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: const BoxDecoration(
          color: Colors.black,
          border: Border(bottom: BorderSide(color: Color(0xFF303634))),
        ),
        alignment: Alignment.center,
        child: Text(
          '${index + 1} ${block.title}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _EpgRuler extends StatelessWidget {
  const _EpgRuler();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _LiveTabState.epgRulerHeight,
      child: Row(
        children: [
          for (var hour = 0; hour < 24; hour++)
            SizedBox(
              width: _LiveTabState.epgHourWidth,
              child: Text(
                '${hour.toString().padLeft(2, '0')}:00',
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EpgProgramRow extends StatelessWidget {
  const _EpgProgramRow({
    required this.block,
    required this.now,
    required this.onTap,
  });

  final LiveScheduleBlock block;
  final DateTime now;
  final VoidCallback onTap;

  String _statusLabel(bool current) {
    if (!current) return block.startLabel;

    final nowSeconds = now.hour * 3600 + now.minute * 60 + now.second;
    final remainingSeconds = math.max(0, block.endSeconds - nowSeconds);
    final hours = remainingSeconds ~/ 3600;
    final minutes = (remainingSeconds % 3600) ~/ 60;

    if (hours > 0 && minutes > 0) return '${hours}h ${minutes}min restantes';
    if (hours > 0) return '${hours}h restantes';
    if (minutes > 0) return '$minutes minutos restantes';
    return 'menos de 1 minuto restante';
  }

  @override
  Widget build(BuildContext context) {
    final startMinutes = block.startSeconds / 60;
    final durationMinutes = (block.endSeconds - block.startSeconds) / 60;
    final width = math.max(
      148.0,
      durationMinutes * _LiveTabState.epgPxPerMinute,
    );
    final current =
        LiveSchedule.carbonDayOfWeek(now) == block.dayOfWeek &&
        block.containsSecond(now.hour * 3600 + now.minute * 60 + now.second);
    final progressWidth = math.min(134.0, width - 24);

    return SizedBox(
      height: _LiveTabState.epgRowHeight,
      child: Stack(
        children: [
          Positioned(
            left: startMinutes * _LiveTabState.epgPxPerMinute,
            top: 0,
            bottom: 4,
            width: width,
            child: Material(
              color: current
                  ? const Color(0xFF1B2128)
                  : const Color(0xFF181E24),
              borderRadius: BorderRadius.circular(6),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: block.isCommercial ? null : onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _statusLabel(current),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFA9ADB2),
                          fontSize: 11,
                          height: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        block.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF6F7F8),
                          fontSize: 12,
                          height: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        key: ValueKey('live-epg-progress-${block.id}'),
                        width: progressWidth,
                        height: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: Color(0xFF7D8288)),
                              FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: block.progressAt(now),
                                child: const ColoredBox(
                                  color: AppChromeColors.watchedProgress,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleImage extends StatelessWidget {
  const _ScheduleImage({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    if (source.startsWith('asset:')) {
      return Image.asset(
        source.substring('asset:'.length),
        fit: BoxFit.cover,
        errorBuilder: _error,
      );
    }
    return Image.network(
      source,
      fit: BoxFit.cover,
      errorBuilder: _error,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : const ColoredBox(color: Color(0xFF202522)),
    );
  }

  Widget _error(BuildContext context, Object error, StackTrace? stack) {
    return const ColoredBox(
      color: Color(0xFF202522),
      child: Icon(Icons.live_tv_outlined, color: Colors.white54),
    );
  }
}

class _LiveGuideLoading extends StatelessWidget {
  const _LiveGuideLoading();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            height: 100,
            child: SkeletonBox(dark: true, borderRadius: 0),
          ),
          const SizedBox(height: 42),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: SkeletonBox(width: 150, height: 18, dark: true),
          ),
          const SizedBox(height: 14),
          const SizedBox(
            height: _LiveTabState.eventCardHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: SkeletonBox(width: 190, dark: true),
            ),
          ),
          const SizedBox(height: 26),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: SkeletonBox(width: 130, height: 18, dark: true),
          ),
        ],
      ),
    );
  }
}

class _LiveScheduleError extends StatelessWidget {
  const _LiveScheduleError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.white70, size: 42),
          const SizedBox(height: 14),
          const Text(
            'Não foi possível carregar a programação',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}
