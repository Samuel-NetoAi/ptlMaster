import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/home_catalog_mix.dart';
import 'package:flutter_test/flutter_test.dart';

ContentCard card(String id, {String type = 'series'}) => ContentCard(
  id: id,
  title: 'Programa $id',
  type: type,
  thumbnailUrl: 'https://catalog/$id.webp',
  releaseYear: 2026,
  isPremium: false,
);

void main() {
  final catalog = List.generate(21, (i) => card('$i'));

  test(
    'rows diversify covers while retaining real IDs and excluding Shorts',
    () {
      final input = [...catalog, catalog.first, card('short', type: 'short')];
      final heads = <String>{};
      for (var i = 0; i < HomeCatalogMix.rows.length; i++) {
        final row = HomeCatalogMix.row(input, 123, i);
        expect(row.length, 8);
        expect(row.map((c) => c.id).toSet().length, 8);
        expect(row.every((c) => catalog.contains(c)), isTrue);
        expect(row.every((c) => c.type == 'series'), isTrue);
        heads.add(row.first.id);
      }
      expect(heads.length, HomeCatalogMix.rows.length);
    },
  );

  test('order is stable during rebuilds and changes with refresh seed', () {
    final original = catalog.map((c) => c.id).toList();
    final row = HomeCatalogMix.row(catalog, 123, 0).map((c) => c.id).toList();
    expect(HomeCatalogMix.row(catalog, 123, 0).map((c) => c.id), row);
    expect(HomeCatalogMix.row(catalog, 456, 0).map((c) => c.id), isNot(row));
    expect(catalog.map((c) => c.id), original);
  });

  test('small and empty catalogs never invent or duplicate cards', () {
    expect(HomeCatalogMix.row([], 123, 0), isEmpty);
    expect(HomeCatalogMix.row([catalog.first], 123, 7), [catalog.first]);
  });

  test(
    'confirmed official program remains visible across random selections',
    () {
      final jerusa = card(HomeCatalogMix.featuredOfficialProgramId);
      for (final seed in [1, 123, 456]) {
        final row = HomeCatalogMix.row([...catalog, jerusa], seed, 0);
        expect(row.first, same(jerusa));
        expect(row.map((item) => item.id).toSet().length, row.length);
      }
    },
  );
}
