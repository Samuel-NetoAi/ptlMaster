import 'package:apptvsim/app/services/offline/offline_download.dart';
import 'package:apptvsim/app/services/offline/offline_download_settings.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/content_detail_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/presentation/widgets/content_download_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_offline_downloads.dart';

class _EmptyWatchlist extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => [];
}

ContentEpisode _episode(String id, int number) => ContentEpisode(
  id: id,
  number: number,
  title: 'Episódio $id',
  synopsis: '',
  durationMinutes: 30,
  thumbnailUrl: '',
);

final _series = ContentDetail(
  id: 'serie',
  title: 'Programa de teste',
  type: 'series',
  heroImageUrl: '',
  thumbnailUrl: 'https://img/poster.jpg',
  synopsis: 'Descrição.',
  releaseYear: 2026,
  isPremium: false,
  genres: const [],
  seasons: [
    ContentSeason(
      id: 's1',
      number: 1,
      title: 'Temporada 1',
      releaseYear: 2026,
      episodes: [_episode('a1', 1), _episode('a2', 2)],
    ),
    ContentSeason(
      id: 's2',
      number: 2,
      title: 'Temporada 2',
      releaseYear: 2026,
      episodes: [_episode('b1', 1), _episode('b2', 2)],
    ),
  ],
);

const _movie = ContentDetail(
  id: 'filme',
  title: 'Filme de teste',
  type: 'movie',
  heroImageUrl: '',
  thumbnailUrl: '',
  synopsis: 'Descrição.',
  releaseYear: 2026,
  isPremium: false,
  genres: [],
  durationMinutes: 100,
);

Future<void> _pumpDetail(WidgetTester tester, ContentDetail detail) async {
  await tester.binding.setSurfaceSize(const Size(432, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        contentDetailProvider.overrideWith((ref, id) async => detail),
        watchlistControllerProvider.overrideWith(_EmptyWatchlist.new),
        catalogMoviesProvider.overrideWith((ref) async => []),
        catalogSeriesProvider.overrideWith((ref) async => []),
        catalogTrendingProvider.overrideWith((ref) async => []),
        catalogNewReleasesProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: ContentDetailPage(contentId: detail.id),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _mainButton =>
    find.byKey(const ValueKey('content-detail-download-action'));

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  late FakeOfflineDownloads downloads;
  late OfflineDownloads original;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    original = OfflineDownloads.instance;
    downloads = FakeOfflineDownloads();
    OfflineDownloads.instance = downloads;
  });
  tearDown(() => OfflineDownloads.instance = original);

  testWidgets('botão segue a temporada escolhida e baixa a temporada toda', (
    tester,
  ) async {
    await _pumpDetail(tester, _series);
    expect(
      find.descendant(
        of: _mainButton,
        matching: find.text('Baixar temporada 1'),
      ),
      findsOneWidget,
    );

    final season2 = find.text('Temporada 2 (2 episódios)');
    await _scrollTo(
      tester,
      find.byKey(const ValueKey('content-detail-season-selector')),
    );
    await tester.ensureVisible(season2);
    await tester.pumpAndSettle();
    await tester.tap(season2);
    await tester.pumpAndSettle();
    // O botão fica numa SliverList preguiçosa acima: rolar de volta.
    await tester.scrollUntilVisible(
      _mainButton,
      -180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: _mainButton,
        matching: find.text('Baixar temporada 2'),
      ),
      findsOneWidget,
    );

    await tester.tap(_mainButton);
    await tester.pumpAndSettle();
    final dialog = find.byKey(const ValueKey('download-confirm-dialog'));
    expect(
      find.descendant(of: dialog, matching: find.text('Baixar temporada 2')),
      findsOneWidget,
    );
    // Só as opções: cada qualidade com o tamanho (2 × 30 min); 720p marcado.
    expect(
      find.descendant(of: dialog, matching: find.text('1,4 GB')),
      findsOneWidget,
    );
    expect(find.textContaining('Wi-Fi'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('download-quality-480p')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('download-confirm-button')));
    // Episódios na fila têm progresso indeterminado: sem pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(downloads.requests.map((request) => request.episodeId), [
      'b1',
      'b2',
    ]);
    expect(downloads.requests.first.seasonNumber, 2);
    expect(downloads.requests.first.posterUrl, 'https://img/poster.jpg');
    expect(
      find.descendant(
        of: _mainButton,
        matching: find.text('Baixando temporada 2 · 0%'),
      ),
      findsOneWidget,
    );
    expect(find.text('Download da temporada 2 iniciado.'), findsOneWidget);
    expect(await OfflineDownloadSettings.instance.quality(), '480p');
  });

  testWidgets('cancelar a confirmação não baixa nada', (tester) async {
    await _pumpDetail(tester, _series);
    await _scrollTo(tester, _mainButton);
    await tester.tap(_mainButton);
    await tester.pumpAndSettle();
    // Fechar o painel (toque fora) não baixa nada.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(downloads.requests, isEmpty);
  });

  testWidgets('filme mostra "Baixar filme" e baixa o conteúdo', (tester) async {
    await _pumpDetail(tester, _movie);
    await _scrollTo(tester, _mainButton);
    expect(
      find.descendant(of: _mainButton, matching: find.text('Baixar filme')),
      findsOneWidget,
    );
    await tester.tap(_mainButton);
    await tester.pumpAndSettle();
    expect(find.text('2,3 GB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('download-confirm-button')));
    await tester.pumpAndSettle();
    expect(downloads.requests.single.contentId, 'filme');
    expect(downloads.requests.single.episodeId, isNull);
  });

  testWidgets('ícone do episódio baixa só aquele episódio', (tester) async {
    await _pumpDetail(tester, _series);
    final icon = find.byTooltip('Baixar episódio 2');
    await _scrollTo(tester, icon);
    await tester.tap(icon);
    // Item na fila mostra progresso indeterminado: não usar pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(downloads.requests.single.episodeId, 'a2');
    expect(find.textContaining('Baixando episódio 2'), findsOneWidget);
    expect(find.byTooltip('Episódio 2 na fila'), findsOneWidget);
  });

  testWidgets('temporada baixada mostra estado e permite remover', (
    tester,
  ) async {
    downloads.setItems([
      for (final id in ['a1', 'a2'])
        FakeOfflineDownloads.queued(
          OfflineDownloadRequest(
            contentId: 'serie',
            contentTitle: 'Programa de teste',
            contentType: 'series',
            posterUrl: '',
            episodeId: id,
            episodeNumber: id == 'a1' ? 1 : 2,
            seasonNumber: 1,
          ),
          state: OfflineDownloadState.completed,
          total: 10,
          done: 10,
        ),
    ]);
    await _pumpDetail(tester, _series);
    await _scrollTo(tester, _mainButton);
    expect(
      find.descendant(
        of: _mainButton,
        matching: find.text('Temporada 1 baixada'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Episódio 1 baixado'), findsOneWidget);
    await tester.tap(_mainButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(downloads.removed, {'serie:a1', 'serie:a2'});
    expect(
      find.descendant(
        of: _mainButton,
        matching: find.text('Baixar temporada 1'),
      ),
      findsOneWidget,
    );
  });

  group('rótulo do botão principal', () {
    DownloadSummary summary({
      int completed = 0,
      int active = 0,
      int failed = 0,
      double progress = 0,
    }) => DownloadSummary(
      total: 3,
      completed: completed,
      active: active,
      failed: failed,
      progress: progress,
    );

    test('estados da temporada', () {
      String label(DownloadSummary value) =>
          downloadButtonLabel(summary: value, isSeason: true, seasonNumber: 2);
      expect(label(summary()), 'Baixar temporada 2');
      expect(
        label(summary(active: 3, progress: 0.456)),
        'Baixando temporada 2 · 45%',
      );
      expect(
        label(summary(completed: 2)),
        'Baixar restantes da temporada 2 (1)',
      );
      expect(
        label(summary(completed: 1, failed: 2)),
        'Tentar baixar novamente',
      );
      expect(label(summary(completed: 3, progress: 1)), 'Temporada 2 baixada');
    });

    test('conteúdo avulso usa o substantivo do tipo', () {
      final done = DownloadSummary(
        total: 1,
        completed: 1,
        active: 0,
        failed: 0,
        progress: 1,
      );
      expect(
        downloadButtonLabel(summary: done, isSeason: false, noun: 'conteúdo'),
        'Conteúdo baixado',
      );
    });
  });
}
