import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Official MJSP PNGs, preserved without tinting, cropping or redrawing.
class ContentRatingBadge extends StatelessWidget {
  const ContentRatingBadge({required this.rating, this.size = 24, super.key});

  final String? rating;
  final double size;
  static const values = ['L', '6', '10', '12', '14', '16', '18'];

  static String? normalize(String? raw) {
    final value = raw?.trim().toUpperCase();
    if (value == 'LIVRE') return 'L';
    if (values.contains(value)) return value;
    return null;
  }

  static String? previewRating(String? rating, String contentId) =>
      normalize(rating) ??
      (kDebugMode
          ? values[contentId.codeUnits.fold<int>(0, (sum, unit) => sum + unit) %
                values.length]
          : null);

  @override
  Widget build(BuildContext context) {
    final value = normalize(rating);
    if (value == null) return const SizedBox.shrink();
    return Tooltip(
      message: value == 'L'
          ? 'Livre para todos os públicos'
          : 'Classificação: $value anos',
      child: Semantics(
        label: value == 'L'
            ? 'Classificação livre'
            : 'Classificação $value anos',
        image: true,
        child: Image.asset(
          'assets/images/ratings/$value.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Preview gallery is only reachable in debug builds, by tapping the badge.
void showRatingPreview(BuildContext context) {
  if (!kDebugMode) return;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Amostras de classificação indicativa',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final rating in ContentRatingBadge.values)
                  ContentRatingBadge(rating: rating, size: 34),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Prévia visual: faixas de demonstração não alteram a classificação cadastrada.',
            ),
          ],
        ),
      ),
    ),
  );
}
