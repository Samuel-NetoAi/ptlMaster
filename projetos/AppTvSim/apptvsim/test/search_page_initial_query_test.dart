import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/domain/search_catalog_source.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingSearchSource implements SearchCatalogSource {
  String? lastQuery;

  @override
  String get id => 'contextual-search-test';

  @override
  bool get supportsContentNavigation => false;

  @override
  Future<List<ContentCard>> getPopular() async => const [];
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => const [];

  @override
  Future<List<ContentCard>> getSuggestions() async => const [];

  @override
  Future<List<ContentCard>> search(String query) async {
    lastQuery = query;
    return const [];
  }
}

void main() {
  testWidgets('SearchPage executa a consulta contextual recebida pela rota', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final source = _RecordingSearchSource();

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: SearchPage(
            initialQuery: 'Programa Atual',
            autofocus: false,
            showTopBar: false,
            catalogSource: source,
            onDtvTap: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.widgetWithText(TextField, 'Programa Atual'), findsOneWidget);
    expect(source.lastQuery, 'Programa Atual');
  });
}
