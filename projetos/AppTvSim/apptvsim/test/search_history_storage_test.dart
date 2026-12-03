import 'package:apptvsim/app/services/search_history_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('histórico de busca fica isolado entre dois canais', () async {
    await SearchHistoryStorage.instance.saveSearch(
      'novela a',
      scope: 'canal-a',
    );
    await SearchHistoryStorage.instance.saveSearch(
      'novela b',
      scope: 'canal-b',
    );

    expect(
      await SearchHistoryStorage.instance.getRecentSearches(scope: 'canal-a'),
      ['novela a'],
    );
    expect(
      await SearchHistoryStorage.instance.getRecentSearches(scope: 'canal-b'),
      ['novela b'],
    );
  });

  test(
    'clear() padrão preserva o histórico de outro canal da mesma conta',
    () async {
      await SearchHistoryStorage.instance.saveSearch(
        'novela do parceiro',
        scope: 'canal-parceiro',
      );

      await SearchHistoryStorage.instance.clear(); // sem scope

      expect(
        await SearchHistoryStorage.instance.getRecentSearches(
          scope: 'canal-parceiro',
        ),
        ['novela do parceiro'],
        reason: 'limpeza explícita de um canal não deve apagar os demais',
      );
    },
  );

  test('clear() com o scope certo limpa só aquele canal', () async {
    await SearchHistoryStorage.instance.saveSearch(
      'novela a',
      scope: 'canal-a',
    );
    await SearchHistoryStorage.instance.saveSearch(
      'novela b',
      scope: 'canal-b',
    );

    await SearchHistoryStorage.instance.clear(scope: 'canal-a');

    expect(
      await SearchHistoryStorage.instance.getRecentSearches(scope: 'canal-a'),
      isEmpty,
    );
    expect(
      await SearchHistoryStorage.instance.getRecentSearches(scope: 'canal-b'),
      ['novela b'],
    );
  });
}
