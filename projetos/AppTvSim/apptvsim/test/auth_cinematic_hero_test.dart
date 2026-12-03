import 'package:apptvsim/features/auth/presentation/widgets/auth_hero_collage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('hero cinematográfico renderiza com redução de movimento', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: AuthHeroCollage(
              height: 360,
              backgroundColor: Colors.black,
              cinematic: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('TV SIM'), findsOneWidget);
    expect(find.text('A Nova TV da Internet'), findsOneWidget);
    final displayedAssets = tester
        .widgetList<Image>(find.byType(Image))
        .map((image) => image.image)
        .whereType<AssetImage>()
        .map((image) => image.assetName)
        .toSet();
    expect(displayedAssets, isNot(contains('assets/images/Capas-05.png')));
    expect(displayedAssets, isNot(contains('assets/images/V2/capas-05.png')));
    expect(tester.takeException(), isNull);
  });
}
