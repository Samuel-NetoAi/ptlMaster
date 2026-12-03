import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/widgets/channel_category_tabs.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_tag.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/home_tab.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyWatchlistController extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => const <WatchlistEntry>[];
}

void main() {
  setUpAll(ApiClient.init);

  testWidgets("header oculta a seleção de canais temporariamente", (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 2200);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = ProviderContainer(
      overrides: [
        catalogHomeTagsProvider.overrideWith(
          (ref) async => const <ContentTag>[
            ContentTag(id: 'all', label: 'Sugestões', slug: 'all'),
          ],
        ),
        catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogMoviesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
        catalogDocumentariesProvider.overrideWith(
          (ref) async => <ContentCard>[],
        ),
        continueWatchingProvider.overrideWith((ref) async => <ProgressEntry>[]),
        watchlistControllerProvider.overrideWith(
          () => _EmptyWatchlistController(),
        ),
      ],
    );
    addTearDown(container.dispose);

    var dtvTapped = false;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: HomeTab(onLibraryTap: () {}, onDtvTap: () => dtvTapped = true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(dtvTapped, isFalse);
    final dtv = find.byTooltip('DTV');
    final categories = find.byKey(const ValueKey('channel-category-tabs'));
    expect(dtv, findsNothing);
    expect(find.byType(ChannelCategoryTabs), findsOneWidget);
    expect(tester.widget<ColoredBox>(categories).color, Colors.transparent);
    expect(dtvTapped, isFalse);
  });
}
