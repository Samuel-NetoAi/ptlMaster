import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:streaming_showcase/app/services/serial_queue.dart';
import 'package:streaming_showcase/features/home/data/models/home_catalog_classification.dart';
import 'package:streaming_showcase/features/home/data/models/home_discovery_policy.dart';
import 'package:streaming_showcase/demo/catalog.dart';
import 'package:streaming_showcase/demo/demo_library.dart';
import 'package:streaming_showcase/demo/showcase_app.dart';

Future<DemoLibrary> library() async {
  final state = DemoLibrary(await SharedPreferences.getInstance());
  await state.load();
  return state;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'original classification uses metadata and groups miniseries as series',
    () {
      final shelves = HomeCatalogClassification.automatic(demoCatalog);
      expect(
        shelves
            .singleWhere((s) => s.id == 'type:series')
            .items
            .map((c) => c.id),
        ['horizon', 'wild'],
      );
      expect(
        HomeCatalogClassification.unique([...demoCatalog, demoCatalog.first]),
        hasLength(6),
      );
      expect(HomeDiscoveryPolicy.hero([], demoCatalog), hasLength(3));
      expect(HomeCatalogClassification.key('  FICÇÃO  '), 'ficcao');
    },
  );

  test('catalog source searches accents and genres', () async {
    final source = DemoCatalogSource();
    expect((await source.search('orbita')).single.id, 'orbit');
    expect(await source.search('inexistente'), isEmpty);
    expect(await source.search('Arte'), hasLength(2));
  });

  test('favorites and independent episode progress survive reload', () async {
    final first = await library();
    await first.toggleFavorite('horizon');
    await first.savePosition('horizon', 0, 42);
    await first.savePosition('horizon', 1, 20);
    await first.savePosition('horizon', 0, 45);
    final second = await library();
    expect(second.favorites, contains('horizon'));
    expect(second.position('horizon', 1), 20);
    expect(second.position('horizon', 0), 45);
    expect(second.lastEpisode('horizon'), 0);
    expect(second.progress('horizon').resumePositionSeconds, 35);
    expect(second.position('horizon'), 45);
  });

  test('load rejects unknown identifiers and invalid episode keys', () async {
    SharedPreferences.setMockInitialValues({
      DemoLibrary.storageKey: '{"favorites":["unknown","orbit"],"positions":{"orbit:0":1000,"orbit:1":-10,"unknown:0":44,"orbit:99":10,"city:0":"bad"},"lastEpisodes":{"horizon":99}}',
    });
    final state = await library();
    expect(state.favorites, {'orbit'});
    expect(state.position('orbit'), 90);
    expect(state.position('orbit', 1), 0);
    expect(state.position('orbit', 99), 0);
    expect(state.lastEpisode('horizon'), 0);
  });

  test(
    'corrupt storage is visible and can be replaced by a deliberate save',
    () async {
      SharedPreferences.setMockInitialValues({
        DemoLibrary.storageKey: '{broken',
      });
      final state = await library();
      expect(state.error, isNotNull);
      await state.toggleFavorite('orbit');
      expect(state.error, isNull);
      expect((await library()).favorites, {'orbit'});
    },
  );

  test(
    'rapid writes keep latest position and clearing removes all local data',
    () async {
      final state = await library();
      await Future.wait([
        state.savePosition('orbit', 0, 20),
        state.savePosition('orbit', 0, 30),
        state.toggleFavorite('orbit'),
      ]);
      expect((await library()).position('orbit'), 30);
      await state.clear();
      final reloaded = await library();
      expect(reloaded.favorites, isEmpty);
      expect(reloaded.hasProgress('orbit'), isFalse);
    },
  );

  test(
    'original serial queue remains ordered and continues after failure',
    () async {
      final queue = SerialQueue();
      final gate = Completer<void>();
      final events = <int>[];
      final first = queue.run(() async {
        await gate.future;
        events.add(1);
        throw StateError('fixture');
      });
      final failure = expectLater(first, throwsStateError);
      final second = queue.run(() async {
        events.add(2);
        return 2;
      });
      gate.complete();
      await failure;
      expect(await second, 2);
      expect(events, [1, 2]);
    },
  );

  testWidgets('real navigation and poster open details and persist favorite', (
    tester,
  ) async {
    final state = await library();
    await tester.pumpWidget(ShowcaseApp(library: state));
    await tester.tap(find.text('Detalhes').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Minha lista'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Minha lista'));
    await tester.pumpAndSettle();
    expect(state.favorites, contains('orbit'));
    expect(find.text('Remover da minha lista'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'orbita');
    await tester.pumpAndSettle();
    expect(find.text('Órbita azul'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'inexistente');
    await tester.pumpAndSettle();
    expect(find.text('Nenhum título encontrado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
