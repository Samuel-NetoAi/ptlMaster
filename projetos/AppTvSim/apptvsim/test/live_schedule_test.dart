import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/domain/live_schedule.dart';
import 'package:apptvsim/features/home/presentation/pages/live_tab.dart';
import 'package:apptvsim/features/home/presentation/providers/live_schedule_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'live_schedule_fixture.dart';

void main() {
  group('LiveSchedule', () {
    test('converte, ordena e localiza o bloco atual da resposta da API', () {
      final schedule = LiveSchedule.fromJson([
        {
          'id': 'commercial',
          'type': 'comercial',
          'day_of_week': 1,
          'start_time': '22:30',
          'end_time': '22:45',
          'content': null,
          'episode': null,
        },
        {
          'id': 'movie',
          'type': 'conteudo',
          'day_of_week': 1,
          'start_time': '20:30',
          'end_time': '22:30',
          'content': {
            'id': 'content-1',
            'title': 'Cinema Especial',
            'type': 'movie',
            'thumbnail_url': 'https://example.com/capa.jpg',
          },
          'episode': null,
        },
      ]);

      expect(schedule.blocks.map((block) => block.id), ['movie', 'commercial']);
      expect(
        schedule.currentAt(DateTime(2026, 8, 17, 21)),
        same(schedule.blocks.first),
      );
      expect(schedule.blocks.first.timeRange, '20:30 – 22:30');
    });

    test('monta o título completo do episódio e aceita 24:00 como fim', () {
      final schedule = LiveSchedule.fromJson([
        {
          'id': 'episode',
          'type': 'conteudo',
          'day_of_week': 0,
          'start_time': '23:00:00',
          'end_time': '24:00:00',
          'content': null,
          'episode': {
            'id': 'episode-5',
            'content_id': 'series-jerusa',
            'title': 'A decisão',
            'number': 5,
            'thumbnail_url': null,
            'series_title': 'Jerusa Defende',
            'season_number': 1,
          },
        },
      ]);

      expect(schedule.blocks.single.title, 'Jerusa Defende T1E5');
      expect(schedule.blocks.single.playbackContentId, 'series-jerusa');
      expect(schedule.blocks.single.playbackEpisodeId, 'episode-5');
      expect(schedule.blocks.single.endLabel, '24:00');
      expect(schedule.currentAt(DateTime(2026, 8, 16, 23, 30)), isNotNull);
    });

    test('preserva os segundos do fim calculado pelo backend', () {
      final schedule = LiveSchedule.fromJson([
        {
          'id': 'exact-duration',
          'type': 'conteudo',
          'day_of_week': 1,
          'start_time': '20:30',
          'end_time': '20:30:13',
          'content': {
            'id': 'content-exact',
            'title': 'Vídeo curto',
            'type': 'movie',
            'thumbnail_url': null,
          },
          'episode': null,
        },
      ]);

      expect(schedule.blocks.single.timeRange, '20:30 – 20:30:13');
      expect(schedule.currentAt(DateTime(2026, 8, 17, 20, 30, 12)), isNotNull);
      expect(schedule.currentAt(DateTime(2026, 8, 17, 20, 30, 13)), isNull);
    });

    test('recusa bloco de conteúdo sem content nem episode', () {
      expect(
        () => LiveSchedule.fromJson([
          {
            'id': 'invalid',
            'type': 'conteudo',
            'day_of_week': 2,
            'start_time': '10:00',
            'end_time': '11:00',
            'content': null,
            'episode': null,
          },
        ]),
        throwsA(isA<LiveScheduleFormatException>()),
      );
    });
  });

  testWidgets('Ao Vivo mostra eventos e o guia horizontal com dados atuais', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final source = StaticLiveScheduleSource(liveScheduleFixture());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [liveScheduleSourceProvider.overrideWithValue(source)],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LiveTab(
            active: true,
            showTopBar: false,
            onDtvTap: () {},
            scheduleScope: 'test-canal',
            clock: () => DateTime(2026, 8, 6, 15, 20),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Eventos Ao Vivo'), findsOneWidget);
    expect(find.text('Programação'), findsOneWidget);
    expect(find.text('TV Sim Notícias — Tarde'), findsWidgets);
    expect(find.text('Intervalo comercial'), findsOneWidget);
    expect(find.text('Jerusa Defende T1E5'), findsOneWidget);
    expect(find.byKey(const ValueKey('live-events-strip')), findsOneWidget);
    expect(find.byKey(const ValueKey('live-epg-grid')), findsOneWidget);
    expect(find.byKey(const ValueKey('epg-ruler')), findsOneWidget);
    expect(source.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('grade vazia usa o estado de não publicado', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveScheduleSourceProvider.overrideWithValue(
            StaticLiveScheduleSource(LiveSchedule.empty),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LiveTab(
            showTopBar: false,
            onDtvTap: () {},
            scheduleScope: 'empty-canal',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Programação ao vivo ainda não publicada'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('falha da API oferece uma ação de nova tentativa', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveScheduleSourceProvider.overrideWithValue(
            FailingLiveScheduleSource(),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: LiveTab(
            active: true,
            showTopBar: false,
            onDtvTap: () {},
            scheduleScope: 'failing-canal',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Não foi possível carregar a programação'),
      findsOneWidget,
    );
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
