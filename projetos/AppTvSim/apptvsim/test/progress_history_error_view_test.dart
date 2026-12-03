import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/progress_history_failure.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/presentation/widgets/progress_history_error_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('falha sem cache não anuncia histórico vazio', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: ProgressHistoryErrorView(
              error: const ProgressHistoryFailure([]),
              buildCache: (_) => const Text('Histórico vazio'),
            ),
          ),
        ),
      ),
    );
    expect(
      find.text('Não foi possível carregar seu histórico.'),
      findsOneWidget,
    );
    expect(find.text('Histórico vazio'), findsNothing);
    expect(find.text('Tentar novamente'), findsOneWidget);
  });

  testWidgets('cache aparece com aviso e retry recarrega provider', (
    tester,
  ) async {
    var attempts = 0;
    const entry = ProgressEntry(
      contentId: 'film',
      title: 'Filme salvo',
      thumbnailUrl: '',
      progressPercent: .5,
      positionSeconds: 120,
    );
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          continueWatchingProvider.overrideWith((ref) async {
            if (++attempts == 1) throw const ProgressHistoryFailure([entry]);
            return [];
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                return ref
                    .watch(continueWatchingProvider)
                    .when(
                      loading: () => const Text('Carregando'),
                      data: (_) => const Text('Atualizado'),
                      error: (error, _) => ProgressHistoryErrorView(
                        error: error,
                        buildCache: (entries) => Text(entries.single.title),
                      ),
                    );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Filme salvo'), findsOneWidget);
    expect(find.textContaining('Exibindo dados salvos'), findsOneWidget);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Atualizado'), findsOneWidget);
    expect(attempts, 2);
  });
}
