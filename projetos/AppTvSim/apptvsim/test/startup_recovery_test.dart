import 'dart:async';
import 'package:apptvsim/app/services/startup_runner.dart';
import 'package:apptvsim/app/startup_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('falha antes do app oferece retry e preserva detalhes privados', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      StartupGate(
        initialize: () async {
          attempts++;
          if (attempts == 1) {
            throw StateError('secret-token https://private.test');
          }
        },
        appBuilder: () => const MaterialApp(home: Text('App pronto')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tentar novamente'), findsOneWidget);
    expect(find.textContaining('secret-token'), findsNothing);
    expect(find.text('App pronto'), findsNothing);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('App pronto'), findsOneWidget);
  });

  testWidgets(
    'não repete inicialização em rebuild e aguarda serviços essenciais',
    (tester) async {
      final done = Completer<void>();
      var attempts = 0;
      final gate = StartupGate(
        initialize: () {
          attempts++;
          return done.future;
        },
        appBuilder: () => const MaterialApp(home: Text('Pronto')),
      );
      await tester.pumpWidget(gate);
      await tester.pump();
      expect(find.text('Abrindo TV Sim…'), findsOneWidget);
      expect(find.text('Pronto'), findsNothing);
      await tester.pumpWidget(gate);
      expect(attempts, 1);
      done.complete();
      await tester.pumpAndSettle();
      expect(find.text('Pronto'), findsOneWidget);
    },
  );

  testWidgets(
    'fechar tela durante inicialização não atualiza widget descartado',
    (tester) async {
      final done = Completer<void>();
      await tester.pumpWidget(
        StartupGate(
          initialize: () => done.future,
          appBuilder: () => const SizedBox(),
        ),
      );
      await tester.pumpWidget(const SizedBox());
      done.completeError(StateError('private'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'falha essencial informa apenas etapa e permite repetir sem apagar dados',
    () async {
      const runner = StartupRunner();
      var calls = 0;
      Future<void> storage() async {
        if (++calls == 1) throw StateError('private');
      }

      await expectLater(
        runner.requiredStep(StartupStage.personalData, storage),
        throwsA(
          isA<StartupFailure>().having(
            (e) => e.stage,
            'stage',
            StartupStage.personalData,
          ),
        ),
      );
      await runner.requiredStep(StartupStage.personalData, storage);
      expect(calls, 2);
    },
  );

  test(
    'serviço opcional falhando ou travado não bloqueia e não registra erro bruto',
    () async {
      final messages = <String?>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => messages.add(message);
      addTearDown(() => debugPrint = previous);
      const runner = StartupRunner(optionalTimeout: Duration(milliseconds: 10));
      await runner.optionalStep(
        StartupStage.cast,
        () => throw StateError('secret-token'),
      );
      final stuck = Completer<void>();
      await runner.optionalStep(StartupStage.links, () => stuck.future);
      stuck.completeError(StateError('late-private-error'));
      await Future<void>.value();
      expect(messages, [
        'TVSIM_STARTUP optional_failed stage=cast',
        'TVSIM_STARTUP optional_failed stage=links',
      ]);
    },
  );
}
