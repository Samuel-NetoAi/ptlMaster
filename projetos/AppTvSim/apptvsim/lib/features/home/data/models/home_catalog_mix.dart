import 'dart:math';

import 'content_card.dart';

/// Visual merchandising preview: references real IDs without relabeling records.
abstract final class HomeCatalogMix {
  static const featuredOfficialProgramId =
      'c7e9f514-3c85-453c-94ab-1a537581f5c0';
  static const rows = [
    (title: 'Séries recomendadas', type: 'series'),
    (title: 'Filmes recomendados', type: 'movie'),
    (title: 'Filmes de ação', type: 'movie'),
    (title: 'Filmes de suspense', type: 'movie'),
    (title: 'Séries para maratonar', type: 'series'),
    (title: 'Comédia para relaxar', type: 'movie'),
    (title: 'Descobertas para você', type: 'series'),
    (title: 'Aventura e emoção', type: 'movie'),
  ];

  static List<ContentCard> shuffled(List<ContentCard> catalog, int seed) {
    final seen = <String>{};
    final deck =
        catalog
            .where((item) => item.type != 'short' && seen.add(item.id))
            .toList()
          ..shuffle(Random(seed));
    final featured = deck.indexWhere(
      (item) => item.id == featuredOfficialProgramId,
    );
    if (featured > 0) deck.insert(0, deck.removeAt(featured));
    return deck;
  }

  static List<ContentCard> row(
    List<ContentCard> catalog,
    int seed,
    int index, {
    int limit = 8,
  }) {
    final deck = shuffled(catalog, seed);
    if (deck.isEmpty) return const [];
    // Distinct leading covers; avoid repeating a card inside the same shelf.
    final start = index % deck.length;
    final rotated = [...deck.skip(start), ...deck.take(start)];
    final rest = rotated.skip(1).toList()..shuffle(Random(seed + index + 1));
    return [rotated.first, ...rest].take(limit).toList();
  }
}
