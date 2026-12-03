import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:go_router/go_router.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/presentation/pages/watchlist_page.dart';

import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:apptvsim/features/home/data/canal_published_sources.dart';
import 'package:apptvsim/features/home/presentation/providers/catalog_providers.dart';
import 'package:apptvsim/features/home/data/models/watchlist_entry.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/sources/library_data_source.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apptvsim/features/shorts/presentation/providers/short_providers.dart';

const canal = Canal(
  id: 'canal',
  slug: 'tv-sim-brasil',
  name: 'TV Sim',
  logoUrl: '',
  headerLogoUrl: null,
  color: '#000000',
  tagline: null,
  displayOrder: 0,
);

class LibraryAdapter implements HttpClientAdapter {
  bool favorite = false;
  bool failFavorite = false;
  final saves = <Map<String, dynamic>>[];
  int activeSaves = 0;
  int maxActiveSaves = 0;
  Map<String, dynamic> get content => {
    'id': 'program',
    'title': 'Programa',
    'type': 'series',
    'thumbnail_url': '',
    'release_year': 2026,
    'is_premium': false,
  };
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    Object data;
    if (options.path.startsWith('/shorts/')) {
      data = {
        'id': 'short-1',
        'title': 'Corte favoritado',
        'video_url': '',
        'duration_seconds': 30,
        'likes_count': 0,
        'views_count': 0,
        'comments_count': 0,
        'user_liked': false,
      };
    } else if (options.path.startsWith('/watchlist')) {
      if (options.method != 'GET' && failFavorite) {
        return ResponseBody.fromString('{}', 500);
      }
      if (options.method == 'POST') favorite = true;
      if (options.method == 'DELETE') favorite = false;
      data = options.method == 'GET'
          ? [
              if (favorite)
                {'id': 'favorite', 'content_id': 'program', 'content': content},
            ]
          : true;
    } else {
      if (options.method == 'PUT') {
        activeSaves++;
        if (activeSaves > maxActiveSaves) maxActiveSaves = activeSaves;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        saves.add(Map<String, dynamic>.from(options.data as Map));
        activeSaves--;
      }
      data = options.method == 'PUT'
          ? {
              'content': content,
              'progress': {...saves.last, 'revision': saves.length},
            }
          : options.path.startsWith('/progress/')
          ? {
              'progress': {
                'revision': saves.length,
                'position_seconds': 0,
                'completed': false,
              },
            }
          : [
              if (saves.isNotEmpty)
                {
                  'content': content,
                  'progress': {...saves.last, 'percent_complete': null},
                },
            ];
    }
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryAdapter adapter;
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_has_token': true,
      'launcher_current_account': 'test@example.com',
    });
    ApiClient.init();
    ApiClient.instance.dio.interceptors.clear();
    adapter = LibraryAdapter();
    ApiClient.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'favoritos persistem adição e remoção e preservam estado se a API falhar',
    () async {
      final container = ProviderContainer(
        overrides: [libraryScopeProvider.overrideWith((ref) => Object())],
      );
      addTearDown(container.dispose);
      expect(await container.read(watchlistControllerProvider.future), isEmpty);
      final controller = container.read(watchlistControllerProvider.notifier);
      await controller.toggle('program');
      expect(
        container.read(watchlistControllerProvider).value!.single.contentId,
        'program',
      );
      await controller.toggle('program');
      expect(container.read(watchlistControllerProvider).value, isEmpty);
      adapter.failFavorite = true;
      await expectLater(controller.toggle('program'), throwsA(anything));
      expect(container.read(watchlistControllerProvider).value, isEmpty);
    },
  );

  test(
    'Shorts favoritados são resolvidos e removidos sem misturar a lista de programas',
    () async {
      final container = ProviderContainer(
        overrides: [libraryScopeProvider.overrideWith((ref) => Object())],
      );
      addTearDown(container.dispose);
      expect(await container.read(favoriteShortsProvider.future), isEmpty);
      final shorts = container.read(shortFavoritesControllerProvider.notifier);
      await shorts.toggle('short-1');
      expect(
        (await container.read(favoriteShortsProvider.future)).single.title,
        'Corte favoritado',
      );
      expect(await container.read(watchlistControllerProvider.future), isEmpty);
      await shorts.toggle('short-1');
      expect(await container.read(favoriteShortsProvider.future), isEmpty);
    },
  );

  testWidgets(
    'Perfil do canal observa o mesmo estado de favoritos do detalhe',
    (tester) async {
      final controller = MemoryWatchlist();
      final container = ProviderContainer(
        overrides: [
          watchlistControllerProvider.overrideWith(() => controller),
          continueWatchingProvider.overrideWith((ref) async => []),
        ],
      );
      addTearDown(container.dispose);
      late LibrarySections sections;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              sections = const CanalLibraryDataSource(canal).watch(ref);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
      expect(sections.favorites.value, isEmpty);
      controller.publish(true);
      await tester.pump();
      expect(sections.favorites.value!.single.contentId, 'program');
      controller.publish(false);
      await tester.pump();
      expect(sections.favorites.value, isEmpty);
    },
  );

  testWidgets('Continuar assistindo no Perfil abre o episódio salvo', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(
              child: LibraryOverview(dataSource: CanalLibraryDataSource(canal)),
            ),
          ),
        ),
        GoRoute(
          path: '/player/:id',
          builder: (_, state) => Scaffold(
            body: Text(
              'Retomando ${state.pathParameters['id']} ${state.uri.queryParameters['episodeId']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          watchlistControllerProvider.overrideWith(MemoryWatchlist.new),
          continueWatchingProvider.overrideWith(
            (ref) async => [
              const ProgressEntry(
                contentId: 'program',
                title: 'Programa',
                thumbnailUrl: '',
                progressPercent: 0.4,
                positionSeconds: 125,
                episodeId: 'ep-2',
              ),
            ],
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final card = find.byKey(const ValueKey('library-continue-card-program'));
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Retomando program ep-2'), findsOneWidget);
  });

  testWidgets('Perfil separa Shorts de programas e abre o Short selecionado', (
    tester,
  ) async {
    final watchlist = MemoryWatchlist();
    final container = ProviderContainer(
      overrides: [
        libraryScopeProvider.overrideWith((ref) => Object()),
        watchlistControllerProvider.overrideWith(() => watchlist),
        continueWatchingProvider.overrideWith((ref) async => []),
      ],
    );
    addTearDown(container.dispose);
    await container.read(watchlistControllerProvider.future);
    watchlist.publish(true);
    await container.read(shortFavoritesControllerProvider.future);
    await container
        .read(shortFavoritesControllerProvider.notifier)
        .toggle('short-1');
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(
              child: LibraryOverview(dataSource: CanalLibraryDataSource(canal)),
            ),
          ),
        ),
        GoRoute(
          path: '/shorts/:id',
          builder: (_, state) => Scaffold(
            body: Text('Short aberto: ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Conteúdos favoritados'), findsOneWidget);
    expect(find.text('Shorts favoritados'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-featured-card-program')),
      findsOneWidget,
    );
    final short = find.byKey(const ValueKey('library-shorts-card-short-1'));
    await tester.ensureVisible(short);
    await tester.tap(short);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Short aberto: short-1'), findsOneWidget);
    router.pop();
    await tester.pump(const Duration(milliseconds: 500));
    await container
        .read(shortFavoritesControllerProvider.notifier)
        .toggle('short-1');
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.byKey(const ValueKey('library-shorts-card-short-1')),
      findsNothing,
    );
    expect(
      container.read(watchlistControllerProvider).value!.single.contentId,
      'program',
    );
  });

  test(
    'salvamentos respeitam ordem e atualizam continuar assistindo sem arredondar para zero',
    () async {
      final container = ProviderContainer(
        overrides: [libraryScopeProvider.overrideWith((ref) => Object())],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        continueWatchingProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      expect(await container.read(continueWatchingProvider.future), isEmpty);
      final playback = await PlayerRepository.instance.beginExplicitPlayback(
        'program',
      );
      await Future.wait([
        PlayerRepository.instance.saveProgress(
          contentId: 'program',
          playbackId: playback,
          episodeId: 'ep-2',
          positionSeconds: 125,
          durationSeconds: 1000,
          completed: false,
        ),
        PlayerRepository.instance.saveProgress(
          contentId: 'program',
          playbackId: playback,
          episodeId: 'ep-2',
          positionSeconds: 2,
          durationSeconds: 1000,
          completed: false,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      final entries = await container.read(continueWatchingProvider.future);
      expect(adapter.maxActiveSaves, 1);
      expect(entries.single.positionSeconds, 2);
      expect(entries.single.episodeId, 'ep-2');
      expect(adapter.saves.last['duration_seconds'], 1000);
      await PlayerRepository.instance.saveProgress(
        contentId: 'program',
        playbackId: playback,
        episodeId: 'ep-2',
        positionSeconds: 1000,
        completed: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(await container.read(continueWatchingProvider.future), isEmpty);
    },
  );
}

class MemoryWatchlist extends WatchlistController {
  @override
  Future<List<WatchlistEntry>> build() async => [];
  void publish(bool favorite) {
    state = AsyncData([
      if (favorite)
        const WatchlistEntry(
          id: 'favorite',
          contentId: 'program',
          addedAt: null,
          content: ContentCard(
            id: 'program',
            title: 'Programa',
            type: 'series',
            thumbnailUrl: '',
            releaseYear: 2026,
            isPremium: false,
          ),
        ),
    ]);
  }
}
