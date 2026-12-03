import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _movieA = ContentCard(
  id: 'movie-a',
  title: 'Filme A',
  type: 'movie',
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
);

const _movieB = ContentCard(
  id: 'movie-b',
  title: 'Filme B',
  type: 'movie',
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
);

void main() {
  testWidgets('categoria ocupa uma linha e rola os seis cards para o lado', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 1200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GridSection(
            title: 'Filmes em Destaque',
            data: AsyncValue.data([_movieA, _movieB]),
            visibleItemCount: 6,
            repeatToFill: true,
          ),
        ),
      ),
    );

    expect(find.byType(GridView), findsNothing);

    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.scrollDirection, Axis.horizontal);
    expect(list.physics, isA<ClampingScrollPhysics>());
    expect(list.semanticChildCount, 6);

    final cards = find.byKey(const ValueKey('channel-poster-card'));
    expect(cards, findsAtLeastNWidgets(3));
    final tops = [
      for (var index = 0; index < cards.evaluate().length; index++)
        tester.getTopLeft(cards.at(index)).dy,
    ];
    expect(tops.toSet(), hasLength(1));

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, 0);
    await tester.drag(find.byType(ListView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
  });
}
