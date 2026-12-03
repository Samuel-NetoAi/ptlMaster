import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/auth/presentation/pages/login_page.dart';
import 'package:apptvsim/app/services/login_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'login lembra somente email opt-in e não expõe contas do aparelho',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'remember_login_email_v1': true,
        'remembered_login_email_v1': 'sam@example.com',
        'saved_accounts_v1':
            '[{"key":"other","email":"other@example.com","name":"Outra conta","last_used_at":"2026-11-23T10:00:00Z"}]',
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(500, 1600);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(theme: AppTheme.dark(), home: const LoginPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Contas neste aparelho'), findsNothing);
      expect(find.text('Outra conta'), findsNothing);
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields[0].controller?.text, 'sam@example.com');
      expect(fields[1].controller?.text, isEmpty);
      expect(fields[1].autofillHints, contains(AutofillHints.password));
      await tester.tap(find.byKey(const ValueKey('login-remember-email')));
      await tester.pumpAndSettle();
      expect(await LoginPreferences.enabled(), false);
      expect(await LoginPreferences.email(), isNull);
    },
  );
}
