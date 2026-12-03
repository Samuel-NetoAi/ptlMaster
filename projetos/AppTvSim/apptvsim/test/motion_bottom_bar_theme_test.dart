import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bottom bar usa geometria compacta', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MotionBottomBar(
            selectedIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final screenWidth = tester.getSize(find.byType(Scaffold)).width;
    final pillSize = tester.getSize(
      find.byKey(const ValueKey('motion-bottom-bar-pill')),
    );

    expect(pillSize.height, 48);
    expect(pillSize.width, screenWidth - 88);
  });

  testWidgets(
    'bottom bar é preta fixa com ícones brancos; só o indicador herda a cor do canal',
    (tester) async {
      const primary = Color(0xFF18C98B);
      final appearance = ChannelAppearance.tvSimBrasil.copyWith(
        primary: primary,
        indicator: primary,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(appearance: appearance),
          home: Scaffold(
            bottomNavigationBar: MotionBottomBar(
              selectedIndex: 0,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      final pill = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('motion-bottom-bar-pill')),
      );
      final indicator = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('motion-bottom-bar-indicator')),
      );
      final selectedIcon = tester.widget<Icon>(find.byIcon(Icons.home_rounded));
      final inactiveIcon = tester.widget<Icon>(
        find.byIcon(Icons.sensors_outlined),
      );
      final context = tester.element(find.byType(MotionBottomBar));

      expect(
        (pill.decoration as BoxDecoration).color,
        MotionBottomBar.basePillColor(context),
      );
      expect(
        (indicator.decoration as BoxDecoration).color,
        primary.withValues(alpha: 0.16),
      );
      expect(selectedIcon.color, MotionBottomBar.baseActiveColor(context));
      expect(inactiveIcon.color, MotionBottomBar.baseInactiveColor(context));
    },
  );

  testWidgets('bottom bar respeita o indicador do contrato publicado', (
    tester,
  ) async {
    const indicatorColor = Color(0xFFC026D3);
    final appearance = ChannelAppearance.tvSimBrasil.copyWith(
      indicator: indicatorColor,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(appearance: appearance),
        home: Scaffold(
          bottomNavigationBar: MotionBottomBar(
            selectedIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final indicator = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('motion-bottom-bar-indicator')),
    );
    expect(
      (indicator.decoration as BoxDecoration).color,
      indicatorColor.withValues(alpha: 0.16),
    );
  });
}
