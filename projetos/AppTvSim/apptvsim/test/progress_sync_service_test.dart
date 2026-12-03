import 'package:apptvsim/app/services/progress_sync_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'retenta ao retomar e enquanto ativo; cancela no segundo plano/dispose',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      final service = ProgressSyncService(
        synchronize: () async {
          calls++;
        },
        retryInterval: const Duration(seconds: 1),
      );
      service.start();
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      final initial = calls;
      expect(initial, greaterThan(0));
      await tester.pump(const Duration(seconds: 1));
      expect(calls, greaterThan(initial));
      service.didChangeAppLifecycleState(AppLifecycleState.paused);
      final paused = calls;
      await tester.pump(const Duration(seconds: 3));
      expect(calls, paused);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(calls, paused + 1);
      service.dispose();
      await tester.pump(const Duration(seconds: 3));
      expect(calls, paused + 1);
    },
  );
}
