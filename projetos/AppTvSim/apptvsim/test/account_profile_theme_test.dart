import 'package:apptvsim/app/services/saved_accounts.dart';
import 'package:apptvsim/features/account/data/account_profiles_repository.dart';
import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/account/data/models/user_settings.dart';
import 'package:apptvsim/features/account/presentation/pages/account_settings_page.dart';
import 'package:apptvsim/features/account/presentation/pages/profile_settings_pages.dart';
import 'package:apptvsim/features/account/presentation/providers/user_settings_providers.dart';
import 'package:apptvsim/features/account/presentation/widgets/profile_banner.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/data/models/progress_entry.dart';
import 'package:apptvsim/features/home/presentation/sources/library_data_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LibrarySource implements LibraryDataSource {
  const _LibrarySource({
    this.continueWatching = const [],
    this.downloads = const [],
  });

  final List<ProgressEntry> continueWatching;
  final List<ContentCard> downloads;

  @override
  String get id => 'profile-test';
  @override
  bool get supportsContentNavigation => false;
  @override
  bool get supportsDownloadedEpisodes => false;
  @override
  LibrarySections watch(WidgetRef ref) => LibrarySections(
    favorites: const AsyncData([]),
    downloads: AsyncData(downloads),
    continueWatching: AsyncData(continueWatching),
  );
}

class _ProfileSettingsController extends UserSettingsController {
  @override
  Future<UserSettings> build() async => const UserSettings(
    id: 'profile-theme-user',
    name: 'Sam Teste',
    email: 'sam@example.com',
    subscriptionStatus: 'active',
    preferredLanguage: 'pt-BR',
    defaultQuality: 'auto',
    autoplayEnabled: true,
    isAdmin: true,
    adminRole: 'editor',
  );
}

Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  String initial = '/settings',
  bool profilesUnavailable = false,
  LibraryDataSource source = const _LibrarySource(),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 1600);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: AccountSettingsPage.routeName,
        builder: (_, _) => Scaffold(
          body: Column(
            children: [
              const Align(
                alignment: Alignment.centerRight,
                child: ProfileSettingsButton(),
              ),
              Expanded(
                child: AccountSettingsPage(
                  embedded: true,
                  libraryDataSource: source,
                ),
              ),
            ],
          ),
        ),
      ),
      GoRoute(
        path: ProfileSettingsPage.routeName,
        builder: (_, _) => const ProfileSettingsPage(),
      ),
      GoRoute(
        path: ManageProfilesPage.routeName,
        builder: (_, _) => const ManageProfilesPage(),
      ),
      GoRoute(
        path: MyAccountPage.routeName,
        builder: (_, _) => const MyAccountPage(),
      ),
      GoRoute(
        path: AppPreferencesPage.routeName,
        builder: (_, _) => const AppPreferencesPage(),
      ),
      GoRoute(
        path: DownloadsSettingsPage.routeName,
        builder: (_, _) => const DownloadsSettingsPage(),
      ),
      GoRoute(path: AboutPage.routeName, builder: (_, _) => const AboutPage()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userSettingsProvider.overrideWith(_ProfileSettingsController.new),
        accountProfilesProvider.overrideWith((ref) async {
          if (profilesUnavailable) throw const AccountProfilesUnavailable();
          return const [
            AccountProfile(id: 'principal', name: 'Sam Teste', isPrimary: true),
            AccountProfile(id: 'filha', name: 'Filha', isPrimary: false),
          ];
        }),
      ],
      child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return router;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SavedAccounts.instance = SavedAccounts();
    ProfileBannerMedia.enableVideo = false;
  });

  testWidgets(
    'servidor sem perfis preserva conta e não oferece criação indisponível',
    (tester) async {
      await _pumpApp(
        tester,
        initial: ProfileSettingsPage.routeName,
        profilesUnavailable: true,
      );
      await tester.pumpAndSettle();
      expect(find.text(AccountProfilesUnavailable.message), findsOneWidget);
      expect(find.text('Não foi possível carregar os perfis.'), findsNothing);
      expect(
        find.byKey(const ValueKey('profile-manage-accounts')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('profile-account-add')), findsNothing);
      expect(find.text('Sam'), findsOneWidget);
      expect(find.text('Minha conta'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('profile-menu-account')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('my-account-page')), findsOneWidget);
    },
  );

  testWidgets('banner do Perfil troca pelo lápis e lembra a escolha', (
    tester,
  ) async {
    await _pumpApp(tester);
    expect(find.byKey(const ValueKey('profile-banner')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-banner-ondas_verdes')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('profile-banner-edit')));
    await tester.pumpAndSettle();
    expect(find.text('Banner do perfil'), findsOneWidget);
    for (final style in ProfileBannerStyle.values) {
      expect(find.text(style.label), findsOneWidget);
    }

    await tester.tap(
      find.byKey(const ValueKey('profile-banner-option-ondas_douradas')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Banner do perfil'), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-banner-ondas_douradas')),
      findsOneWidget,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('profile_banner_v1_default'), 'ondas_douradas');
  });

  testWidgets('Perfil mostra identidade e acervo na ordem da referência', (
    tester,
  ) async {
    await _pumpApp(tester);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('profile-identity-name')))
          .data,
      'Sam Teste',
    );
    // Sem sidebar, sem painel administrativo e sem Baixados vazio.
    expect(find.byKey(const ValueKey('profile-sidebar')), findsNothing);
    expect(find.text('Painel Administrativo'), findsNothing);
    expect(find.text('Baixados'), findsNothing);

    final continueY = tester.getTopLeft(find.text('Continuar assistindo')).dy;
    final favoritesY = tester.getTopLeft(find.text('Conteúdos favoritos')).dy;
    final shortsY = tester.getTopLeft(find.text('Shorts favoritos')).dy;
    expect(continueY, lessThan(favoritesY));
    expect(favoritesY, lessThan(shortsY));
  });

  testWidgets('Continuar assistindo usa card largo com tempo restante', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      source: const _LibrarySource(
        continueWatching: [
          ProgressEntry(
            contentId: 'c1',
            title: 'O Que Você Quer?',
            thumbnailUrl: '',
            progressPercent: 0.5,
            episodeId: 'e4',
            positionSeconds: 1920,
            durationSeconds: 3840,
            seasonNumber: 1,
            episodeNumber: 4,
          ),
        ],
      ),
    );
    final card = find.byKey(const ValueKey('library-continue-card-c1'));
    expect(card, findsOneWidget);
    expect(
      tester.getSize(card).width,
      greaterThan(tester.getSize(card).height),
    );
    expect(find.text('S01 E04 · 32 min restantes'), findsOneWidget);
  });

  testWidgets('Baixados aparece no Perfil só quando há download', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      source: const _LibrarySource(
        downloads: [
          ContentCard(
            id: 'serie',
            title: 'Série baixada',
            type: 'series',
            thumbnailUrl: '',
            releaseYear: 2026,
            isPremium: false,
          ),
        ],
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Baixados'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Baixados'), findsOneWidget);
  });

  testWidgets('identidade do Perfil não duplica o acesso da engrenagem', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('profile-identity')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-settings-page')), findsNothing);
    expect(
      find.byKey(const ValueKey('profile-settings-button')),
      findsOneWidget,
    );
  });

  testWidgets('engrenagem abre a página de configurações com o menu', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('profile-settings-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-settings-page')), findsOneWidget);
    for (final label in [
      'Minha conta',
      'Configurações',
      'Downloads',
      'Sobre a TV SIM',
      'Sair',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Gerenciar perfis'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-account-principal')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('profile-account-add')), findsOneWidget);
  });

  testWidgets(
    'mostra perfis da conta sem expor contas independentes do aparelho',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'auth_has_token': true,
        'auth_account_id': 'conta-a',
        'saved_accounts_v1':
            '[{"key":"conta-b","email":"outro@example.com","name":"Outra conta","last_used_at":"2026-11-18T10:00:00Z"}]',
      });
      await _pumpApp(tester, initial: ProfileSettingsPage.routeName);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('profile-account-principal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('profile-account-filha')),
        findsOneWidget,
      );
      expect(find.text('Outra conta'), findsNothing);
      expect(find.text('outro@example.com'), findsNothing);
      await tester.tap(find.text('Gerenciar perfis'));
      await tester.pumpAndSettle();
      expect(find.text('Criar perfil'), findsOneWidget);
      expect(find.text('Entrar com outro e-mail neste aparelho'), findsNothing);
    },
  );

  testWidgets('Minha conta edita dados e oferece câmera e galeria', (
    tester,
  ) async {
    await _pumpApp(tester, initial: MyAccountPage.routeName);
    await tester.pumpAndSettle();

    expect(find.text('Dados pessoais'), findsOneWidget);
    expect(find.text('Alterar senha'), findsOneWidget);
    expect(find.text('Remover conta'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('my-account-name')))
          .controller
          ?.text,
      'Sam Teste',
    );
    await tester.tap(find.byKey(const ValueKey('my-account-avatar')));
    await tester.pumpAndSettle();
    expect(find.text('Tirar foto'), findsOneWidget);
    expect(find.text('Escolher da galeria'), findsOneWidget);
  });

  testWidgets('Configurações só habilita salvar depois de mudar algo', (
    tester,
  ) async {
    await _pumpApp(tester, initial: AppPreferencesPage.routeName);
    await tester.pumpAndSettle();

    FilledButton save() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Salvar'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('preferences-autoplay')));
    await tester.pump();
    expect(save().onPressed, isNotNull);
  });
}
