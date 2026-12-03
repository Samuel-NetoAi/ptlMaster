import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/dtv/presentation/pages/dtv_coming_soon_page.dart';
import 'package:apptvsim/features/dtv/presentation/widgets/dtv_partners_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('DTV destaca o aviso sobre o carrossel de parceiros', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark(), home: const DtvComingSoonPage()),
    );
    await tester.pump(const Duration(milliseconds: 1200));

    expect(find.byType(DtvPartnersCarousel), findsOneWidget);
    expect(find.text('TV da Nova Geração'), findsOneWidget);
    expect(find.text('Em breve'), findsOneWidget);
    expect(
      find.textContaining('Novos canais, novas histórias'),
      findsOneWidget,
    );
    expect(find.byTooltip('Voltar'), findsOneWidget);
  });

  testWidgets('DTV mantém a composição sem overflow em tela compacta', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark(), home: const DtvComingSoonPage()),
    );
    await tester.pump(const Duration(milliseconds: 1200));

    expect(find.text('Em breve'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
