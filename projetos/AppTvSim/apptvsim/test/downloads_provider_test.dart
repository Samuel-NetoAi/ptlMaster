import 'package:apptvsim/app/services/offline/offline_download.dart';
import 'package:apptvsim/app/services/offline/offline_downloads.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/data/canal_published_sources.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/sources/library_data_source.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/watchlist_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/shorts/presentation/providers/short_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_offline_downloads.dart';

class _EmptyWatchlist extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => [];
}

const _onlineProgram = ContentCard(
  id: 'online-only',
  title: 'Programa disponível online',
  type: 'series',
  thumbnailUrl: '',
  releaseYear: 2026,
  isPremium: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final legacy in [
    <String>[],
    ['old-episode'],
  ]) {
    test(
      'catálogo e exclusões legadas $legacy não comprovam downloads',
      () async {
        SharedPreferences.setMockInitialValues({
          'removed_downloaded_episode_ids': legacy,
        });
        final container = ProviderContainer(
          overrides: [
            catalogSeriesProvider.overrideWith((ref) async => [_onlineProgram]),
            contentDetailProvider.overrideWith(
              (ref, id) => throw StateError(
                'Baixados não deve buscar episódios do catálogo online',
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        expect(await container.read(catalogSeriesProvider.future), [
          _onlineProgram,
        ]);
        expect(await container.read(downloadsProvider.future), isEmpty);
        container.invalidate(downloadsProvider);
        expect(await container.read(downloadsProvider.future), isEmpty);
      },
    );
  }

  test('Baixados não depende da disponibilidade da API do catálogo', () async {
    final container = ProviderContainer(
      overrides: [
        catalogSeriesProvider.overrideWith(
          (ref) => throw StateError('API offline'),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(await container.read(downloadsProvider.future), isEmpty);
  });

  for (final embedded in [false, true]) {
    testWidgets(
      'biblioteca ${embedded ? 'no Perfil' : 'separada'} sem downloads orienta a baixar',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(432, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await _pumpLibrary(tester, embedded: embedded);
        expect(find.text('Baixados'), findsOneWidget);
        expect(find.textContaining('Nenhum download ainda.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('library-downloads-online-only')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final viaChannel in [false, true]) {
    testWidgets('Baixados lista downloads locais com estado de cada episódio'
        '${viaChannel ? ' (fonte do canal principal)' : ''}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(432, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      OfflineDownloadRequest request(String id, int number) =>
          OfflineDownloadRequest(
            contentId: 'serie',
            contentTitle: 'Série baixada',
            contentType: 'series',
            posterUrl: '',
            episodeId: id,
            episodeTitle: 'Capítulo $number',
            episodeNumber: number,
            seasonNumber: 1,
            durationMinutes: 30,
          );
      final original = OfflineDownloads.instance;
      addTearDown(() => OfflineDownloads.instance = original);
      final fake = FakeOfflineDownloads([
        FakeOfflineDownloads.queued(
          request('e1', 1),
          state: OfflineDownloadState.completed,
          total: 10,
          done: 10,
          bytes: 1200000000,
        ),
        FakeOfflineDownloads.queued(
          request('e2', 2),
          state: OfflineDownloadState.downloading,
          total: 10,
          done: 5,
        ),
      ]);
      OfflineDownloads.instance = fake;

      await _pumpLibrary(tester, embedded: false, channel: viaChannel);
      final card = find.byKey(const ValueKey('library-downloads-card-serie'));
      expect(card, findsOneWidget);
      expect(find.textContaining('Nenhum download ainda.'), findsNothing);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('Baixados — Série baixada'), findsOneWidget);
      expect(find.text('E1 · Capítulo 1'), findsOneWidget);
      expect(find.text('Baixado · 30 min · 1,2 GB'), findsOneWidget);
      expect(find.text('Baixando · 50%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

const _primaryCanal = Canal(
  id: 'primary-id',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: '',
  headerLogoUrl: null,
  color: '#111111',
  tagline: null,
  displayOrder: 1,
);

Future<void> _pumpLibrary(
  WidgetTester tester, {
  required bool embedded,
  bool channel = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        watchlistControllerProvider.overrideWith(_EmptyWatchlist.new),
        favoriteShortsProvider.overrideWith((ref) async => []),
        continueWatchingProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: embedded
            ? const Scaffold(
                body: SingleChildScrollView(child: LibraryOverview()),
              )
            : WatchlistPage(
                onDtvTap: () {},
                showTopBar: false,
                dataSource: channel
                    ? const CanalLibraryDataSource(_primaryCanal)
                    : tvSimLibraryDataSource,
              ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
