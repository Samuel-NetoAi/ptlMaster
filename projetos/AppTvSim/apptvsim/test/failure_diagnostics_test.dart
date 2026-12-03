import 'dart:async';
import 'dart:convert';
import 'package:apptvsim/app/services/failure_diagnostics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'grava apenas metadados fechados e restaura depois de reabrir',
    () async {
      final log = FailureDiagnostics();
      addTearDown(log.dispose);
      await log.initialize();
      log.record(
        FailureArea.authentication,
        FailureOperation.loadSession,
        PlatformException(
          code: 'secret-code',
          message:
              'token=secret email=user@example.com https://signed.test/key',
        ),
      );
      await log.flush();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(FailureDiagnostics.storageKey)!;
      for (final secret in [
        'secret',
        'email',
        'example.com',
        'https',
        'signed.test',
        'token',
      ]) {
        expect(raw, isNot(contains(secret)));
      }
      final restored = FailureDiagnostics();
      addTearDown(restored.dispose);
      await restored.initialize();
      expect(restored.recent.single['area'], 'authentication');
      expect(restored.recent.single['category'], 'platform');
      expect(restored.recent.single.keys.toSet(), {
        'area',
        'operation',
        'category',
        'time',
        'count',
      });
    },
  );

  test(
    'limita histórico, agrega repetições e protege snapshot contra alteração',
    () async {
      final log = FailureDiagnostics(capacity: 3);
      addTearDown(log.dispose);
      for (var i = 0; i < 5; i++) {
        log.record(
          FailureArea.startup,
          FailureOperation.api,
          StateError('private'),
        );
        log.record(
          FailureArea.startup,
          FailureOperation.links,
          TimeoutException('private'),
        );
      }
      log.record(
        FailureArea.startup,
        FailureOperation.links,
        TimeoutException('another'),
      );
      expect(log.recent.length, 3);
      expect(log.recent.last['count'], 2);
      expect(() => log.recent.last['count'] = 8, throwsUnsupportedError);
      await log.flush();
    },
  );

  test('descarta esquema inválido e campos privados ao carregar', () async {
    SharedPreferences.setMockInitialValues({
      FailureDiagnostics.storageKey: jsonEncode([
        {
          'area': 'startup',
          'operation': 'api',
          'category': 'unexpected',
          'time': '2026-11-16T00:00:00Z',
          'count': 1,
          'token': 'secret',
        },
        {
          'area': 'user@example.com',
          'operation': 'api',
          'category': 'unexpected',
          'time': '2026-11-16T00:00:00Z',
          'count': 1,
        },
      ]),
    });
    final log = FailureDiagnostics();
    addTearDown(log.dispose);
    await log.initialize();
    expect(log.recent.length, 1);
    expect(log.recent.single.containsKey('token'), false);
    await log.flush();
    expect(
      (await SharedPreferences.getInstance()).getString(
        FailureDiagnostics.storageKey,
      ),
      isNot(contains('secret')),
    );
  });

  test('armazenamento malformado não impede registrar nova falha', () async {
    SharedPreferences.setMockInitialValues({
      FailureDiagnostics.storageKey: '{broken',
    });
    final log = FailureDiagnostics();
    addTearDown(log.dispose);
    await log.initialize();
    log.record(
      FailureArea.player,
      FailureOperation.recoverPlayer,
      StateError('private'),
    );
    await log.flush();
    expect(log.recent.single['area'], 'player');
  });
}
