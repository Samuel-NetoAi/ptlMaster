import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/domain/search_catalog_source.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source implements SearchCatalogSource {
  @override
  String get id => 'autosave-test';
  @override
  bool get supportsContentNavigation => false;
  @override
  Future<List<ContentCard>> getPopular() async => [];
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => const [];
  @override
  Future<List<ContentCard>> getSuggestions() async => [];
  @override
  Future<List<ContentCard>> search(String query) async => [
    ContentCard(
      id: 'id-$query',
      title: 'Resultado $query',
      type: 'series',
      thumbnailUrl: '',
      releaseYear: 2026,
      isPremium: false,
    ),
  ];
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: SearchPage(
        autofocus: false,
        showTopBar: false,
        catalogSource: _Source(),
        onDtvTap: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<List<String>> _history() =>
    SearchHistoryStorage.instance.getRecentSearches(scope: 'autosave-test');

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 400)); // debounce + busca
  await tester.pump();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('só pesquisar já registra em Buscas recentes', (tester) async {
    await _pump(tester);
    await _type(tester, 'jerusa');
    expect(await _history(), isEmpty);

    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump();
    expect(await _history(), ['jerusa']);
  });

  testWidgets('a mesma digitação não deixa rastro de termos parciais', (
    tester,
  ) async {
    await _pump(tester);
    for (final partial in ['je', 'jeru', 'jerusa defende']) {
      await _type(tester, partial);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
    }
    await _type(tester, 'selfie');
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump();

    expect(await _history(), ['selfie', 'jerusa defende']);
  });

  testWidgets('sair da tela antes do prazo ainda registra', (tester) async {
    await _pump(tester);
    await _type(tester, 'tertulianos');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(await _history(), ['tertulianos']);
  });
}
