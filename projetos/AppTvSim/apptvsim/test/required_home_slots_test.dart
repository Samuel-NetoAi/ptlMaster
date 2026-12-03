import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget subject(Widget child) {
    return MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }

  testWidgets('prateleira obrigatória vazia preserva sua posição', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        const CarouselSection(
          title: 'Exclusivos obrigatórios',
          data: AsyncValue<List<ContentCard>>.data([]),
          preserveWhenUnavailable: true,
        ),
      ),
    );

    expect(find.text('Exclusivos obrigatórios'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('channel-required-shelf-placeholder')),
      findsOneWidget,
    );
  });

  testWidgets('prateleira opcional vazia continua oculta', (tester) async {
    await tester.pumpWidget(
      subject(
        const CarouselSection(
          title: 'Minha lista opcional',
          data: AsyncValue<List<ContentCard>>.data([]),
        ),
      ),
    );

    expect(find.text('Minha lista opcional'), findsNothing);
    expect(
      find.byKey(const ValueKey('channel-required-shelf-placeholder')),
      findsNothing,
    );
  });

  testWidgets('hero indisponível mantém a proporção canônica', (tester) async {
    await tester.pumpWidget(
      subject(const SizedBox(width: 320, child: ChannelHeroUnavailable())),
    );

    expect(
      tester.getSize(
        find.byKey(const ValueKey('channel-required-hero-placeholder')),
      ),
      Size(320, 320 / ChannelLayoutTokens.heroAspectRatio),
    );
  });
}
