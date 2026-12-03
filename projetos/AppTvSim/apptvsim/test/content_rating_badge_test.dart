import 'package:apptvsim/app/widgets/content_rating_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('all seven official rating assets load in preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final rating in ContentRatingBadge.values)
                ContentRatingBadge(rating: rating),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });

  test(
    'unknown ratings are not displayed as a fabricated release classification',
    () {
      expect(ContentRatingBadge.normalize('Livre'), 'L');
      expect(ContentRatingBadge.normalize('16'), '16');
      expect(ContentRatingBadge.normalize('PG-13'), isNull);
      expect(ContentRatingBadge.normalize(null), isNull);
    },
  );
}
