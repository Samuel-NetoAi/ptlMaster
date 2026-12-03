import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_chrome_colors.dart';
import '../../../../app/widgets/skeleton.dart';
import '../../../home/presentation/pages/watchlist_page.dart';
import '../../../home/presentation/sources/library_data_source.dart';
import '../../../home/presentation/widgets/app_top_bar.dart';
import '../providers/user_settings_providers.dart';
import '../widgets/creator_profile_section.dart';
import '../widgets/profile_banner.dart';
import '../widgets/profile_widgets.dart';
import 'profile_settings_pages.dart';

/// Engrenagem que abre as configurações do Perfil (página própria).
class ProfileSettingsButton extends StatelessWidget {
  const ProfileSettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey('profile-settings-button'),
      tooltip: 'Configurações',
      onPressed: () => context.push(ProfileSettingsPage.routeName),
      // Branco fixo: o IconButton usaria a cor do canal (some no rosa).
      color: Colors.white,
      icon: const Icon(Icons.settings_outlined, size: 26),
    );
  }
}

/// Aba Perfil: avatar e nome no topo, depois o acervo (Continuar assistindo,
/// favoritos, Shorts, publicações e baixados). Configurações ficam na
/// engrenagem, em páginas próprias.
class AccountSettingsPage extends ConsumerWidget {
  const AccountSettingsPage({
    super.key,
    this.embedded = false,
    this.active = true,
    this.libraryDataSource = tvSimLibraryDataSource,
  });

  static const routeName = '/settings';

  /// Aba visível: só então o vídeo do banner toca.
  final bool active;

  /// Quando verdadeira, a página vive dentro do ChannelShell: o cabeçalho
  /// (logo + engrenagem) vem do shell e há espaço reservado para a barra.
  final bool embedded;
  final LibraryDataSource libraryDataSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsProvider);
    final profile = settings.value;
    final accent = profileAccent(context);
    final list = ListView(
      key: ValueKey('profile-library-scroll-${libraryDataSource.id}'),
      primary: false,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(0, 8, 0, embedded ? 118 : 36),
      children: [
        switch (settings) {
          AsyncData(value: final value?) => ProfileBanner(
            active: active,
            child: _ProfileIdentity(
              name: value.name,
              avatarUrl: value.avatarUrl,
              accent: accent,
            ),
          ),
          AsyncError() => Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
            child: _ProfileUnavailableNotice(
              onRetry: () => ref.invalidate(userSettingsProvider),
            ),
          ),
          _ => const SizedBox(
            height: ProfileBanner.height,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: _ProfileIdentitySkeleton(),
            ),
          ),
        },
        // Respiro entre o banner e o primeiro carrossel.
        const SizedBox(height: 36),
        ProfileLibraryOverview(
          dataSource: libraryDataSource,
          publications: profile == null
              ? null
              : CreatorProfileSection(
                  key: ValueKey(
                    'own-creator-profile-${profile.id}-${libraryDataSource.id}',
                  ),
                  userId: profile.id,
                  embedded: true,
                  showHeader: false,
                ),
        ),
      ],
    );
    final body = KeyedSubtree(key: const ValueKey('profile-page'), child: list);
    if (embedded) return body;
    return Scaffold(
      backgroundColor: AppChromeColors.background(context),
      body: _ProfileGlow(
        child: Column(
          children: [
            AppTopBar(
              onDtvTap: () {},
              transparentBackground: true,
              leading: IconButton(
                tooltip: 'Voltar',
                color: Colors.white,
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              ),
              trailing: const ProfileSettingsButton(),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Aba Perfil completa dentro do shell: barra do canal (logo + engrenagem)
/// e página, sob o mesmo brilho na cor do canal.
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.libraryDataSource,
    required this.onDtvTap,
    this.active = true,
  });

  final LibraryDataSource libraryDataSource;
  final VoidCallback onDtvTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return _ProfileGlow(
      child: Column(
        children: [
          AppTopBar(
            onDtvTap: onDtvTap,
            transparentBackground: true,
            trailing: const ProfileSettingsButton(),
          ),
          Expanded(
            child: AccountSettingsPage(
              embedded: true,
              active: active,
              libraryDataSource: libraryDataSource,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fundo preto com brilho suave no canto superior direito (cor do canal).
class _ProfileGlow extends StatelessWidget {
  const _ProfileGlow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Com gradiente o BoxDecoration ignora `color`: o preto vai por baixo,
    // senão aparece o cinza do shell nas áreas transparentes.
    return ColoredBox(
      color: AppChromeColors.background(context),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(1.15, -1.05),
            radius: 1.25,
            colors: [
              profileAccent(context).withValues(alpha: 0.20),
              profileAccent(context).withValues(alpha: 0.05),
              Colors.transparent,
            ],
            stops: const [0, 0.45, 1],
          ),
        ),
        child: child,
      ),
    );
  }
}

class _ProfileIdentity extends StatelessWidget {
  const _ProfileIdentity({
    required this.name,
    required this.avatarUrl,
    required this.accent,
  });

  final String name;
  final String? avatarUrl;
  final Color accent;

  static const _nameStyle = TextStyle(
    color: Colors.white,
    fontSize: 28,
    height: 1.1,
    letterSpacing: -0.6,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) {
    final displayName = name.isEmpty ? 'Seu perfil' : name;
    return InkWell(
      key: const ValueKey('profile-identity'),
      borderRadius: BorderRadius.circular(48),
      child: Row(
        children: [
          ProfileAvatar(
            name: name,
            avatarUrl: avatarUrl,
            size: 76,
            ringColor: Colors.white,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Nome com peso de título: branco que desce para prata. A
                // sombra vai numa camada própria por baixo; dentro do
                // ShaderMask ela viraria um halo cinza.
                Stack(
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _nameStyle.copyWith(
                        color: Colors.transparent,
                        shadows: const [
                          Shadow(color: Color(0x99000000), blurRadius: 16),
                        ],
                      ),
                    ),
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white, Color(0xFFC9CDD3)],
                      ).createShader(rect),
                      child: Text(
                        displayName,
                        key: const ValueKey('profile-identity-name'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _nameStyle,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileIdentitySkeleton extends StatelessWidget {
  const _ProfileIdentitySkeleton();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SkeletonBox(width: 76, height: 76, borderRadius: 38),
        SizedBox(width: 18),
        SkeletonBox(width: 140, height: 22, borderRadius: 6),
      ],
    );
  }
}

/// Aviso compacto quando os dados da conta não carregam; não esconde o acervo.
class _ProfileUnavailableNotice extends StatelessWidget {
  const _ProfileUnavailableNotice({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('profile-offline-library'),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF15181B),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, color: theme.colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Não foi possível carregar sua conta.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Seus downloads continuam disponíveis abaixo.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    );
  }
}
