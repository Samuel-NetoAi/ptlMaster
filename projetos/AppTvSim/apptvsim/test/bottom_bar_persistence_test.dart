import 'package:dio/dio.dart';
import 'package:apptvsim/app/router/app_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/channel_page_contract.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/content_tag.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/main_shell_page.dart';
import 'package:apptvsim/features/home/presentation/pages/search_page.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/presentation/widgets/channel_shell.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _jerusaCard = ContentCard(
  id: 's1',
  title: 'Jerusa Defende',
  type: 'series',
  thumbnailUrl: '',
  releaseYear: 2025,
  isPremium: false,
);

class _FakeWatchlistController extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => const [
    WatchlistEntry(
      id: 's1',
      contentId: 's1',
      addedAt: null,
      content: _jerusaCard,
    ),
  ];
}

class _FakeUserSettingsController extends UserSettingsController {
  @override
  Future<UserSettings> build() async => const UserSettings(
    id: 'test-user',
    name: 'Ana Sim',
    email: 'ana@example.com',
    subscriptionStatus: 'active',
    preferredLanguage: 'pt-BR',
    defaultQuality: 'auto',
    autoplayEnabled: true,
  );
}

void main() {
  setUpAll(ApiClient.init);
  setUp(() async {
    ApiClient.instance.dio.interceptors.clear();
    ApiClient.instance.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {'data': <dynamic>[], 'has_more': false, 'next_cursor': null},
          ),
        ),
      ),
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    while (AppRouter.authNotifier.isLoading) {
      await Future<void>.delayed(Duration.zero);
    }
  });

  testWidgets(
    'bottom bar continua visível após "Ver tudo" em Continuar assistindo '
    '(Issue 102 — antes empilhava /watchlist e derrubava a barra)',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1080, 2200);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          catalogEditorialShelvesProvider.overrideWith((ref) async => []),
          catalogHomeTagsProvider.overrideWith((ref) async => <ContentTag>[]),
          catalogTrendingProvider.overrideWith((ref) async => <ContentCard>[]),
          catalogNewReleasesProvider.overrideWith(
            (ref) async => <ContentCard>[],
          ),
          catalogMoviesProvider.overrideWith((ref) async => <ContentCard>[]),
          catalogSeriesProvider.overrideWith((ref) async => <ContentCard>[]),
          catalogDocumentariesProvider.overrideWith(
            (ref) async => <ContentCard>[],
          ),
          continueWatchingProvider.overrideWith(
            (ref) async => <ProgressEntry>[
              const ProgressEntry(
                contentId: 's1',
                title: 'Jerusa Defende',
                thumbnailUrl: '',
                progressPercent: 0.4,
              ),
            ],
          ),
          watchlistControllerProvider.overrideWith(
            () => _FakeWatchlistController(),
          ),
          userSettingsProvider.overrideWith(_FakeUserSettingsController.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const MainShellPage(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      // Sanity check: estamos na Home, dentro do shell, com a bottom bar.
      expect(find.byType(MotionBottomBar), findsOneWidget);
      expect(find.byType(ChannelShell), findsOneWidget);
      expect(find.text('Continue assistindo'), findsOneWidget);
      for (final page in ChannelPage.values) {
        expect(
          find.byKey(
            ValueKey(ChannelPageContract.surfaceKey(page)),
            skipOffstage: false,
          ),
          findsOneWidget,
        );
      }

      final seeAllFinder = find.byKey(const ValueKey('channel-shelf-see-all'));
      await tester.ensureVisible(seeAllFinder);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(seeAllFinder);
      await tester.pump(const Duration(milliseconds: 400));

      // A troca deve ter sido só para a aba Perfil (IndexedStack), nunca um
      // push: a bottom bar segue montada e não há nada para dar pop.
      expect(find.byType(MotionBottomBar), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(MainShellPage))).canPop(),
        isFalse,
      );
      expect(
        find.byKey(const ValueKey('profile-library-overview')),
        findsOneWidget,
      );
      expect(find.text('Continuar assistindo'), findsOneWidget);
      // Sem downloads, Baixados fica fora do Perfil (layout de 18/11).
      expect(find.text('Baixados'), findsNothing);

      // A busca também é uma superfície auxiliar do shell: abrir pelo header
      // não pode empilhar uma rota que esconda a barra inferior.
      tester
          .widget<MotionBottomBar>(find.byType(MotionBottomBar))
          .onSelected(0);
      await tester.pump(const Duration(milliseconds: 400));
      // O header flutuante reaparece ao rolar para cima; não pertence ao scroll.
      final homeScroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      homeScroll.position.jumpTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('home-search-button')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(SearchPage), findsOneWidget);
      expect(find.byType(MotionBottomBar), findsOneWidget);
      expect(
        tester
            .widget<MotionBottomBar>(find.byType(MotionBottomBar))
            .selectedIndex,
        ChannelPage.home.index,
      );
      expect(
        Navigator.of(tester.element(find.byType(MainShellPage))).canPop(),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump();
    },
  );
}
