import 'package:apptvsim/app/router/app_router.dart';
import 'package:apptvsim/features/auth/data/launcher_profile_store.dart';
import 'package:apptvsim/features/auth/presentation/pages/welcome_page.dart';
import 'package:apptvsim/features/canais/data/canal_store.dart';
import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tvSimCanal = Canal(
  id: '711f221c-fcc8-4de1-8fc3-b85221a57d4c',
  slug: 'tv-sim-brasil',
  name: 'TV Sim Brasil',
  logoUrl: 'asset:assets/branding/app_icon.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 1,
);

const _grupoRhSimCanal = Canal(
  id: 'f7f2b6f0-6f36-4d9c-9c0e-000000000000',
  slug: 'grupo-rhsim',
  name: 'GrupoRHSim',
  logoUrl: 'asset:assets/images/partners/grupo_rhsim/launcher_icon.png',
  headerLogoUrl: 'asset:assets/images/partners/grupo_rhsim/header_logo.png',
  color: '#18C98B',
  tagline: null,
  displayOrder: 2,
);

const _str6amingCanal = Canal(
  id: '2f2bd92f-8e62-46e5-92ff-c9d7bfbc15a3',
  slug: 'str6aming',
  name: 'STR6AMING',
  logoUrl: 'asset:assets/images/partners/str6aming/launcher_icon.png',
  headerLogoUrl: 'asset:assets/images/partners/str6aming/launcher_icon.png',
  color: '#C03AF3',
  tagline: 'Jogue. Assista. Conecte.',
  displayOrder: 3,
);

const _rosaStreamCanal = Canal(
  id: '85ed231b-8b21-41df-b32e-70a500000001',
  slug: 'rosa-stream',
  name: 'ROSA STREAM',
  logoUrl: 'asset:assets/images/partners/rosa_stream/launcher_icon.webp',
  headerLogoUrl: 'asset:assets/images/partners/rosa_stream/header_logo.webp',
  color: '#FF2F7D',
  tagline: 'Assista. Sinta. Compartilhe.',
  displayOrder: 4,
);

const _canalNaoAprovado1 = Canal(
  id: 'extra-1',
  slug: 'consequunt-extra',
  name: 'Consequunt...',
  logoUrl: 'asset:assets/branding/app_icon.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 3,
);

const _canalNaoAprovado2 = Canal(
  id: 'extra-2',
  slug: 'nihil-occae',
  name: 'Nihil Occae...',
  logoUrl: 'asset:assets/branding/app_icon.png',
  headerLogoUrl: null,
  color: '#17C984',
  tagline: null,
  displayOrder: 4,
);

const _canais = [
  _tvSimCanal,
  _grupoRhSimCanal,
  _str6amingCanal,
  _rosaStreamCanal,
  _canalNaoAprovado1,
  _canalNaoAprovado2,
];

// "Canais como objetos" (Fase 6): o launcher não filtra mais no cliente —
// GET /api/canais (real) já só devolve canal com featured_in_launcher=true,
// então o app renderiza exatamente o que a API manda, sem lista própria de
// aprovação. Este fixture representa "o que a API já filtrou" — o par
// _canalNaoAprovado1/2 acima simula um canal real mas NÃO destacado, que na
// prática nunca chega ao app (é cortado no backend, não aqui).
const _featuredCanais = [
  _tvSimCanal,
  _grupoRhSimCanal,
  _str6amingCanal,
  _rosaStreamCanal,
];

Future<void> _saveGuestName([String name = 'Visitante']) {
  return LauncherProfileStore.instance.saveDisplayName(
    name,
    authenticated: false,
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CanalStore.instance.clear();
  });

  testWidgets('primeiro acesso vem antes do launcher', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
    );
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 580));

    expect(
      find.byKey(const ValueKey('first-access-welcome-screen')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('launcher-page-view')), findsNothing);

    final continueFinder = find.byKey(const ValueKey('welcome-name-continue'));
    final continueButton = tester.widget<FilledButton>(continueFinder);
    expect(tester.getSize(continueFinder).height, 44);
    expect(
      continueButton.style?.backgroundColor?.resolve(<WidgetState>{}),
      Colors.white,
    );
    expect(
      continueButton.style?.foregroundColor?.resolve(<WidgetState>{}),
      const Color(0xFF17131A),
    );

    await tester.enterText(
      find.byKey(const ValueKey('welcome-name-field')),
      'Samuel',
    );
    await tester.tap(find.byKey(const ValueKey('welcome-name-continue')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('first-access-welcome-screen')),
      findsNothing,
    );
    expect(find.text('Bem-vindo, Samuel'), findsOneWidget);
    expect(find.byKey(const ValueKey('launcher-page-view')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('launcher mostra os cinco aplicativos iniciais', (tester) async {
    await _saveGuestName();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _featuredCanais)),
    );
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('Adicionar'), findsOneWidget);
    expect(find.text('TV Sim Brasil'), findsOneWidget);
    expect(find.text('GrupoRHSim'), findsOneWidget);
    expect(find.text('STR6AMING'), findsOneWidget);
    expect(find.text('ROSA STREAM'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('partner-app-icon-grupo-rhsim')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('partner-app-icon-str6aming')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('partner-app-icon-rosa-stream')),
      findsOneWidget,
    );
    expect(find.text('CENTRAL DE PARCEIROS'), findsNothing);
    expect(find.text('Bem-vindo, Visitante'), findsOneWidget);
    expect(find.byKey(const ValueKey('launcher-header-band')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('launcher-header-top-fill')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('launcher-profile-photo')),
      findsOneWidget,
    );
    for (var index = 0; index < 19; index++) {
      expect(
        find.byKey(ValueKey('partner-placeholder-$index')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('partner-placeholder-19')), findsNothing);
    expect(
      tester.getCenter(find.byKey(const ValueKey('partner-placeholder-18'))).dy,
      greaterThan(700),
    );

    final header = tester.getRect(
      find.byKey(const ValueKey('launcher-header-band')),
    );
    final firstRowIcon = tester.getRect(
      find.byKey(const ValueKey('partner-app-icon-grupo-rhsim')),
    );
    final secondRowIcon = tester.getRect(
      find.byKey(const ValueKey('partner-placeholder-0')),
    );
    expect(
      firstRowIcon.top - header.bottom,
      moreOrLessEquals(secondRowIcon.top - firstRowIcon.bottom, epsilon: 0.01),
    );
    expect(find.bySemanticsLabel('Página 1 de 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GrupoRHSim desativado não troca canal nem abre o shell', (
    tester,
  ) async {
    // isAuthenticatedOverride: true lê o nome do bucket autenticado, não
    // do visitante — _saveGuestName salva no bucket errado pra este caso.
    await LauncherProfileStore.instance.saveDisplayName(
      'Fulano',
      authenticated: true,
    );
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const WelcomePage(
            isAuthenticatedOverride: true,
            canaisOverride: _canais,
          ),
        ),
        GoRoute(
          path: '/main',
          builder: (_, state) => Text(
            'main:${(state.extra as Canal?)?.slug}',
            textDirection: TextDirection.ltr,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(
      find.byKey(const ValueKey('partner-app-icon-grupo-rhsim')),
    );
    await tester.pumpAndSettle();

    expect(CanalStore.instance.current, isNull);
    expect(find.text('main:grupo-rhsim'), findsNothing);
    expect(find.text('Este canal ainda não está disponível.'), findsOneWidget);
  });

  testWidgets('GrupoRHSim desativado não encaminha visitante ao login', (
    tester,
  ) async {
    await _saveGuestName();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const WelcomePage(
            isAuthenticatedOverride: false,
            canaisOverride: _canais,
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) =>
              const Text('login', textDirection: TextDirection.ltr),
        ),
        GoRoute(
          path: '/main',
          builder: (_, state) => Text(
            'main:${(state.extra as Canal?)?.slug}',
            textDirection: TextDirection.ltr,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(
      find.byKey(const ValueKey('partner-app-icon-grupo-rhsim')),
    );
    await tester.pumpAndSettle();

    expect(CanalStore.instance.current, isNull);
    expect(find.text('login'), findsNothing);
    expect(find.text('Este canal ainda não está disponível.'), findsOneWidget);
    expect(find.text('main:grupo-rhsim'), findsNothing);
  });

  testWidgets('TV Sim Brasil continua exigindo login do visitante', (
    tester,
  ) async {
    await _saveGuestName();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const WelcomePage(
            isAuthenticatedOverride: false,
            canaisOverride: _canais,
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) =>
              const Text('login', textDirection: TextDirection.ltr),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(
      find.byKey(const ValueKey('partner-app-icon-tv-sim-brasil')),
    );
    await tester.pumpAndSettle();

    expect(CanalStore.instance.current?.slug, 'tv-sim-brasil');
    expect(find.text('login'), findsOneWidget);
  });

  testWidgets('STR6AMING desativado não troca canal nem abre o shell', (
    tester,
  ) async {
    await LauncherProfileStore.instance.saveDisplayName(
      'Fulano',
      authenticated: true,
    );
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const WelcomePage(
            isAuthenticatedOverride: true,
            canaisOverride: _canais,
          ),
        ),
        GoRoute(
          path: '/main',
          builder: (_, state) => Text(
            'main:${(state.extra as Canal?)?.slug}',
            textDirection: TextDirection.ltr,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byKey(const ValueKey('partner-app-icon-str6aming')));
    await tester.pumpAndSettle();

    expect(CanalStore.instance.current, isNull);
    expect(find.text('main:str6aming'), findsNothing);
    expect(find.text('Este canal ainda não está disponível.'), findsOneWidget);
  });

  testWidgets('ROSA STREAM desativado não troca canal nem abre o shell', (
    tester,
  ) async {
    await LauncherProfileStore.instance.saveDisplayName(
      'Fulano',
      authenticated: true,
    );
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const WelcomePage(
            isAuthenticatedOverride: true,
            canaisOverride: _featuredCanais,
          ),
        ),
        GoRoute(
          path: '/main',
          builder: (_, state) => Text(
            'main:${(state.extra as Canal?)?.slug}',
            textDirection: TextDirection.ltr,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(
      find.byKey(const ValueKey('partner-app-icon-rosa-stream')),
    );
    await tester.pumpAndSettle();

    expect(CanalStore.instance.current, isNull);
    expect(find.text('main:rosa-stream'), findsNothing);
    expect(find.text('Este canal ainda não está disponível.'), findsOneWidget);
  });

  testWidgets('sem canal persistido, o launcher não mostra o botão de voltar', (
    tester,
  ) async {
    await _saveGuestName();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
    );
    await tester.pump(const Duration(milliseconds: 700));

    expect(
      find.byKey(const ValueKey('launcher-resume-last-canal')),
      findsNothing,
    );
  });

  testWidgets(
    'com um canal persistido, o launcher oferece voltar pra ele e reabre o mesmo destino',
    (tester) async {
      // "Canais como objetos" (Fase 6): todo canal — migrado ou não — exige
      // login e abre o MainShellPage com o Canal explícito, não mais a rota
      // /partners/:partnerId (aposentada junto do sistema antigo).
      await LauncherProfileStore.instance.saveDisplayName(
        'Fulano',
        authenticated: true,
      );
      await CanalStore.instance.select(_tvSimCanal);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(432, 900);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const WelcomePage(
              isAuthenticatedOverride: true,
              canaisOverride: _featuredCanais,
            ),
          ),
          GoRoute(
            path: '/main',
            builder: (_, state) => Text(
              'main:${(state.extra as Canal?)?.slug}',
              textDirection: TextDirection.ltr,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Voltar'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      final backPosition = tester.getTopLeft(
        find.byKey(const ValueKey('launcher-resume-last-canal')),
      );
      final addPosition = tester.getTopLeft(
        find.byKey(const ValueKey('launcher-add-channel')),
      );
      final tvSimPosition = tester.getTopLeft(
        find.byKey(const ValueKey('partner-app-icon-tv-sim-brasil')),
      );
      expect(backPosition.dx, lessThan(addPosition.dx));
      expect(addPosition.dx, lessThan(tvSimPosition.dx));

      await tester.tap(
        find.byKey(const ValueKey('launcher-resume-last-canal')),
      );
      await tester.pumpAndSettle();

      expect(CanalStore.instance.current?.slug, 'tv-sim-brasil');
      expect(find.text('main:tv-sim-brasil'), findsOneWidget);
    },
  );

  testWidgets('cada canal do launcher recebe um número sequencial', (
    tester,
  ) async {
    await _saveGuestName();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _featuredCanais)),
    );
    await tester.pump(const Duration(milliseconds: 700));

    expect(
      find.byKey(const ValueKey('launcher-channel-number-badge')),
      findsNWidgets(4),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets(
    'busca do launcher filtra canais por nome e por número, sem afetar Adicionar',
    (tester) async {
      await _saveGuestName();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(432, 900);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      await tester.pumpWidget(
        const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
      );
      await tester.pump(const Duration(milliseconds: 700));

      // Escondida por padrão — não deve afetar o grid paginado normal.
      expect(find.byKey(const ValueKey('launcher-search-field')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('launcher-search-toggle')));
      await tester.pump();

      expect(
        find.byKey(const ValueKey('launcher-search-field')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('launcher-search-field')),
        'grupo',
      );
      await tester.pump();

      expect(find.text('GrupoRHSim'), findsOneWidget);
      expect(find.text('STR6AMING'), findsNothing);
      expect(find.text('Adicionar'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('launcher-search-field')),
        '3',
      );
      await tester.pump();

      expect(find.text('STR6AMING'), findsOneWidget);
      expect(find.text('GrupoRHSim'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('launcher-search-close')));
      await tester.pump();

      expect(find.byKey(const ValueKey('launcher-search-field')), findsNothing);
      expect(find.byKey(const ValueKey('launcher-page-view')), findsOneWidget);
    },
  );

  testWidgets('launcher navega lateralmente entre páginas de aplicativos', (
    tester,
  ) async {
    await _saveGuestName();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
    );
    await tester.pump(const Duration(milliseconds: 700));

    await tester.drag(
      find.byKey(const ValueKey('launcher-page-view')),
      const Offset(-380, 0),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Página 2 de 2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('partner-placeholder-19')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Adicionar abre um único modal de nome ou número', (
    tester,
  ) async {
    await _saveGuestName();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();

    expect(find.text('Adicionar canal'), findsOneWidget);
    expect(find.text('Nome ou número do canal'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-channel-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-channel-submit')), findsOneWidget);
    expect(find.text('Sugerir um parceiro'), findsNothing);
    expect(find.text('Quero ser parceiro'), findsNothing);
  });

  testWidgets('primeiro acesso revela Bem, Vindo e o campo em sequência', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(432, 900);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: WelcomePage(
          isAuthenticatedOverride: true,
          canaisOverride: _canais,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));

    expect(find.text('Bem'), findsOneWidget);
    expect(find.text('Vindo'), findsNothing);
    expect(find.byKey(const ValueKey('welcome-name-field')), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Vindo'), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome-name-field')), findsNothing);

    await tester.pump(const Duration(milliseconds: 580));
    expect(find.byKey(const ValueKey('welcome-name-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('welcome-name-field')),
      'Felipe Santos',
    );
    await tester.tap(find.byKey(const ValueKey('welcome-name-continue')));
    await tester.pumpAndSettle();

    expect(find.text('Bem-vindo, Felipe Santos'), findsOneWidget);
    expect(
      await LauncherProfileStore.instance.getDisplayName(authenticated: true),
      'Felipe Santos',
    );
  });

  test('cada conta recebe seu próprio primeiro acesso e nome', () async {
    await LauncherProfileStore.instance.beginAuthenticatedSession(
      'primeira@tvsim.com',
    );
    expect(
      await LauncherProfileStore.instance.getDisplayName(authenticated: true),
      isNull,
    );
    await LauncherProfileStore.instance.saveDisplayName('Primeira Pessoa');

    await LauncherProfileStore.instance.beginAuthenticatedSession(
      'segunda@tvsim.com',
    );
    expect(
      await LauncherProfileStore.instance.getDisplayName(authenticated: true),
      isNull,
    );
    await LauncherProfileStore.instance.saveDisplayName('Segunda Pessoa');

    await LauncherProfileStore.instance.beginAuthenticatedSession(
      'primeira@tvsim.com',
    );
    expect(
      await LauncherProfileStore.instance.getDisplayName(authenticated: true),
      'Primeira Pessoa',
    );

    await LauncherProfileStore.instance.endAuthenticatedSession();
    expect(
      await LauncherProfileStore.instance.getDisplayName(authenticated: false),
      isNull,
    );
  });

  test(
    'nome informado antes do launcher acompanha a primeira autenticação',
    () async {
      await _saveGuestName('Samuel');

      await LauncherProfileStore.instance.beginAuthenticatedSession(
        'samuel@tvsim.com',
      );

      expect(
        await LauncherProfileStore.instance.getDisplayName(authenticated: true),
        'Samuel',
      );
      expect(
        await LauncherProfileStore.instance.getDisplayName(
          authenticated: false,
        ),
        isNull,
      );
    },
  );

  testWidgets(
    'nome já salvo não é perdido quando a autenticação resolve depois do 1º load',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(432, 900);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      // Simula uma conta que já passou pelo primeiro acesso antes (nome
      // salvo), mas cujo AuthNotifier ainda não tinha confirmado o token
      // quando o WelcomePage montou — reproduz o cenário em que o launcher
      // carrega como "Visitante" e só autentica um instante depois.
      await LauncherProfileStore.instance.beginAuthenticatedSession(
        'atrasado@tvsim.com',
      );
      await LauncherProfileStore.instance.saveDisplayName('Nome Salvo');
      await _saveGuestName();

      await tester.pumpWidget(
        const MaterialApp(home: WelcomePage(canaisOverride: _canais)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      AppRouter.authNotifier.setAuthenticated(true);
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Bem-vindo, Nome Salvo'), findsOneWidget);
      expect(find.byKey(const ValueKey('welcome-name-field')), findsNothing);

      AppRouter.authNotifier.setAuthenticated(false);
    },
  );
}
