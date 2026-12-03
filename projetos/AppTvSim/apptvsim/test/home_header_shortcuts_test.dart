import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_tag.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/home_tab.dart';
import 'package:apptvsim/features/home/presentation/widgets/app_top_bar.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/app/widgets/user_avatar_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyWatchlistController extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => const <WatchlistEntry>[];
}

Future<void> _pumpHome(
  WidgetTester tester, {
  VoidCallback? onSearchTap,
  Size size = const Size(1080, 2200),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final container = ProviderContainer(
    overrides: [
      catalogEditorialShelvesProvider.overrideWith((ref) async => []),
      catalogHomeTagsProvider.overrideWith((ref) async => <ContentTag>[]),
      catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
      catalogNewReleasesProvider.overrideWith((ref) async => <ContentCard>[]),
      catalogMoviesProvider.overrideWith((ref) async => <ContentCard>[]),
      catalogSeriesProvider.overrideWith(
        (ref) async => List.generate(
          12,
          (i) => ContentCard(
            id: 'series-$i',
            title: 'Programa $i',
            type: 'series',
            thumbnailUrl: '',
            releaseYear: 2026,
            isPremium: false,
            genres: ['Tema ${i ~/ 4}'],
          ),
        ),
      ),
      catalogDocumentariesProvider.overrideWith((ref) async => <ContentCard>[]),
      continueWatchingProvider.overrideWith((ref) async => <ProgressEntry>[]),
      watchlistControllerProvider.overrideWith(
        () => _EmptyWatchlistController(),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: HomeTab(
            onLibraryTap: () {},
            onDtvTap: () {},
            onSearchTap: onSearchTap,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(ApiClient.init);

  testWidgets('header oculta DTV e mantém Pesquisa funcionando', (
    tester,
  ) async {
    var searchTapped = false;
    await _pumpHome(
      tester,
      size: const Size(393, 852),
      onSearchTap: () => searchTapped = true,
    );

    expect(find.text('Busca'), findsOneWidget);
    final dtv = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'DTV',
    );
    expect(dtv, findsNothing);
    final search = find.byKey(const ValueKey('home-search-button'));
    expect(tester.getSize(search).height, 44);
    final searchButton = tester.widget<TextButton>(search);
    expect(
      searchButton.style?.foregroundColor?.resolve({}),
      Colors.white.withValues(alpha: 0.65),
    );
    await tester.tap(find.byKey(const ValueKey('home-search-button')));
    await tester.pump();

    expect(searchTapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header preto reserva espaço antes dos programas em destaque', (
    tester,
  ) async {
    await _pumpHome(tester, size: const Size(393, 852));

    final header = find.byKey(const ValueKey('app-top-bar'));
    final scroll = find.byKey(const ValueKey('canonical-home-scroll'));
    final headerContainer = tester.widget<Container>(header);

    expect(headerContainer.color, Colors.transparent);
    expect(
      tester
          .widget<ColoredBox>(
            find.byKey(const ValueKey('home-header-background')),
          )
          .color,
      Colors.black,
    );
    final clearance = find.byKey(const ValueKey('home-header-clearance'));
    expect(tester.getBottomLeft(clearance).dy, tester.getBottomLeft(header).dy);
    expect(tester.getTopLeft(header).dy, tester.getTopLeft(scroll).dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header desliza e retorna com tarja preta', (tester) async {
    await _pumpHome(tester, size: const Size(393, 852));
    final scroll = find.byKey(const ValueKey('canonical-home-scroll'));
    final slide = find.byKey(const ValueKey('home-header-slide'));
    final background = find.byKey(const ValueKey('home-header-background'));
    expect(tester.widget<ColoredBox>(background).color, Colors.black);

    await tester.drag(scroll, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedSlide>(slide).offset, const Offset(0, -1));
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('app-top-bar'))).dy,
      lessThanOrEqualTo(0),
    );

    await tester.drag(scroll, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedSlide>(slide).offset, Offset.zero);
    expect(tester.widget<ColoredBox>(background).color, Colors.black);

    await tester.drag(scroll, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedSlide>(slide).offset, Offset.zero);
    expect(tester.widget<ColoredBox>(background).color, Colors.black);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'header não tem mais o ícone de Cast (função removida — Issue 101)',
    (tester) async {
      await _pumpHome(tester);
      expect(find.byTooltip('Cast'), findsNothing);
    },
  );

  testWidgets('header não expõe mais controles de tema ou perfil', (
    tester,
  ) async {
    await _pumpHome(tester, onSearchTap: () {});

    expect(find.byTooltip('Mudar para tema claro'), findsNothing);
    expect(find.byTooltip('Mudar para tema escuro'), findsNothing);
    expect(find.byType(UserAvatarBadge), findsNothing);
  });

  testWidgets('header mantém o logo horizontal da TV Sim Brasil', (
    tester,
  ) async {
    await _pumpHome(tester);

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/images/app_icon-removebg.png',
      ),
      findsOneWidget,
    );
  });

  testWidgets('header não aplica escala específica por canal', (tester) async {
    final appearance = ChannelAppearance.tvSimBrasil.copyWith(
      logoSource: 'assets/images/partners/str6aming/launcher_icon.png',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(appearance: appearance),
        home: Scaffold(
          body: AppTopBar(onDtvTap: () {}, onSearchTap: () {}),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('app-top-bar-logo-scale')), findsNothing);
  });
}
