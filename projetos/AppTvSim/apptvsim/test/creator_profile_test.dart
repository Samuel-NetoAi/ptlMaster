import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/account/data/creator_profile_repository.dart';
import 'package:apptvsim/features/account/presentation/widgets/creator_profile_section.dart';
import 'package:apptvsim/features/shorts/data/models/short_video.dart';
import 'package:apptvsim/features/shorts/presentation/widgets/short_page_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Repository extends CreatorProfileRepository {
  _Repository({this.self = false});
  final bool self;
  bool following = false;
  bool failFollow = false;
  CreatorProfile get profile => CreatorProfile(
    id: 'author-id',
    name: 'Nome público',
    followers: following ? 8 : 7,
    shortsCount: 2,
    isSelf: self,
    isFollowing: following,
  );
  @override
  Future<CreatorProfile> getProfile(String id) async => profile;
  @override
  Future<CreatorShortsPage> getShorts(String id, {String? cursor}) async =>
      CreatorShortsPage([
        if (cursor == null)
          const CreatorShort(id: 'short-1', title: 'Corte 1', thumbnail: ''),
        if (cursor != null) ...[
          const CreatorShort(id: 'short-1', title: 'Corte 1', thumbnail: ''),
          const CreatorShort(id: 'short-2', title: 'Corte 2', thumbnail: ''),
        ],
      ], cursor == null ? 'next' : null);
  @override
  Future<CreatorProfile> setFollowing(String id, bool follow) async {
    if (failFollow) throw Exception('sem rede');
    following = follow;
    return profile;
  }
}

void main() {
  testWidgets(
    'perfil próprio reúne publicações e abre exatamente o Short tocado',
    (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: SingleChildScrollView(
                child: CreatorProfileSection(
                  userId: 'author-id',
                  repository: _Repository(self: true),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/shorts/:id',
            builder: (_, state) => Scaffold(
              body: Text('Reproduzindo ${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      expect(find.text('Meus Shorts'), findsOneWidget);
      expect(find.text('7 seguidores · 2 Shorts'), findsOneWidget);
      expect(find.text('Seguir'), findsNothing);
      await tester.tap(find.text('Carregar mais Shorts'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('creator-short-short-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('creator-short-short-2')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('creator-short-short-2')));
      await tester.pumpAndSettle();
      expect(find.text('Reproduzindo short-2'), findsOneWidget);
    },
  );

  testWidgets('seguir usa resposta da API e falha não inventa seguidor', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: CreatorProfileSection(
              userId: 'author-id',
              repository: repository,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir'));
    await tester.pumpAndSettle();
    expect(find.text('8 seguidores · 2 Shorts'), findsOneWidget);
    repository.failFollow = true;
    await tester.tap(find.text('Seguindo'));
    await tester.pump();
    expect(find.text('8 seguidores · 2 Shorts'), findsOneWidget);
    expect(find.text('Seguindo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('nome do autor usa ID real para abrir perfil', (tester) async {
    const short = ShortVideo(
      id: 'cut',
      videoUrl: '',
      durationSeconds: 10,
      likesCount: 0,
      viewsCount: 0,
      commentsCount: 0,
      userLiked: false,
      creator: 'Nome público',
      creatorProfileId: 'author-id',
      title: 'Corte',
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: ShortCaption(short: short)),
        ),
        GoRoute(
          path: '/creators/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Perfil ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('short-creator-cut')));
    await tester.pumpAndSettle();
    expect(find.text('Perfil author-id'), findsOneWidget);
  });
}
