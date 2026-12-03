import 'dart:async';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/domain/search_catalog_source.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedSource implements SearchCatalogSource {
  final requests = <String, Completer<List<ContentCard>>>{};
  @override
  String get id => 'race-test';
  @override
  bool get supportsContentNavigation => false;
  @override
  Future<List<ContentCard>> getPopular() async => [];
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => const [];
  @override
  Future<List<ContentCard>> getSuggestions() async => [];
  @override
  Future<List<ContentCard>> search(String query) =>
      (requests[query] = Completer<List<ContentCard>>()).future;
}

const _result = ContentCard(
  id: 'dynamic-id',
  title: 'Programa final',
  type: 'series',
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
);

Future<_DelayedSource> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final source = _DelayedSource();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: SearchPage(
        autofocus: false,
        showTopBar: false,
        catalogSource: source,
        onDtvTap: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return source;
}

void main() {
  for (final staleError in [false, true]) {
    testWidgets(
      'old ${staleError ? 'error' : 'empty response'} cannot overwrite newer results',
      (tester) async {
        final source = await _pump(tester);
        await tester.enterText(find.byType(TextField), 'te');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.enterText(find.byType(TextField), 'te conto uai');
        await tester.pump(const Duration(milliseconds: 400));
        source.requests['te conto uai']!.complete([_result]);
        await tester.pumpAndSettle();
        if (staleError) {
          source.requests['te']!.completeError(Exception('network'));
        } else {
          source.requests['te']!.complete([]);
        }
        await tester.pumpAndSettle();
        expect(find.text('Programa final'), findsWidgets);
        expect(find.text('Nenhum resultado encontrado'), findsNothing);
        expect(
          find.textContaining('Não foi possível buscar agora'),
          findsNothing,
        );
      },
    );
  }
  testWidgets('clearing query invalidates outstanding search', (tester) async {
    final source = await _pump(tester);
    await tester.enterText(find.byType(TextField), 'te');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), '');
    source.requests['te']!.complete([_result]);
    await tester.pumpAndSettle();
    expect(find.text('Programa final'), findsNothing);
  });
  testWidgets('old reply during debounce cannot populate the new query', (
    tester,
  ) async {
    final source = await _pump(tester);
    await tester.enterText(find.byType(TextField), 'te');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), 'outro');
    source.requests['te']!.complete([_result]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Programa final'), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    source.requests['outro']!.complete([]);
    await tester.pumpAndSettle();
  });
}
