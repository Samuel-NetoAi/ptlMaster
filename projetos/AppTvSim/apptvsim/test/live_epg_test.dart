import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/presentation/pages/live_tab.dart';
import 'package:apptvsim/features/home/presentation/providers/live_schedule_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'live_schedule_fixture.dart';

void main() {
  testWidgets('Ao Vivo usa carrossel de eventos e EPG em vez da semana', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveScheduleSourceProvider.overrideWithValue(
            StaticLiveScheduleSource(liveScheduleFixture()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LiveTab(
            showTopBar: false,
            onDtvTap: () {},
            scheduleScope: 'epg-test',
            clock: () => DateTime(2026, 8, 6, 15, 20),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Eventos Ao Vivo'), findsOneWidget);
    expect(find.text('Programação'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-events-strip')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-epg-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('epg-ruler')), findsOneWidget);
    final player = find.byKey(const ValueKey('live-featured-player'));
    final playerSize = tester.getSize(player);
    expect(playerSize.width / playerSize.height, closeTo(16 / 9, .01));
    expect(
      find.descendant(of: player, matching: find.byType(GestureDetector)),
      findsNothing,
    );
    expect(find.text('Programação semanal'), findsNothing);
    expect(find.byKey(const ValueKey('live-day-selector')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('programas publicados aparecem nos cards e na grade', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveScheduleSourceProvider.overrideWithValue(
            StaticLiveScheduleSource(liveScheduleFixture()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LiveTab(
            showTopBar: false,
            onDtvTap: () {},
            scheduleScope: 'current-programs-test',
            clock: () => DateTime(2026, 8, 6, 14),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('TV Sim Notícias — Tarde'), findsWidgets);
    expect(find.textContaining('Jerusa Defende T1E5'), findsWidgets);
    expect(find.textContaining('Intervalo comercial'), findsWidgets);
    expect(find.text('2h restantes'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('live-epg-progress-afternoon')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('live-epg-channel-afternoon')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('live-epg-channel-afternoon')),
        matching: find.byType(Image),
      ),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('live-epg-progress-morning')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('live-epg-progress-episode')),
      findsOneWidget,
    );

    double progressFor(String id) {
      final progress = find.descendant(
        of: find.byKey(ValueKey('live-epg-progress-$id')),
        matching: find.byType(FractionallySizedBox),
      );
      return tester.widget<FractionallySizedBox>(progress).widthFactor!;
    }

    expect(progressFor('morning'), 1);
    expect(progressFor('afternoon'), .5);
    expect(progressFor('episode'), 0);
    expect(tester.takeException(), isNull);
  });
}
