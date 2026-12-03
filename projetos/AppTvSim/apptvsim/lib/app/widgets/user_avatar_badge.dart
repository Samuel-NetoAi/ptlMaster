import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/presentation/pages/account_settings_page.dart';
import '../../features/account/presentation/providers/user_settings_providers.dart';
import 'initials_avatar.dart';
import 'skeleton.dart';

/// Badge circular com a foto/iniciais do usuário logado. Sempre navega para
/// [AccountSettingsPage] ao ser tocado — reutilizado no header da Home e no
/// topo da Biblioteca, que mostravam as mesmas iniciais fixas ("MA") para
/// qualquer usuário.
class UserAvatarBadge extends ConsumerWidget {
  const UserAvatarBadge({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsProvider);

    return Tooltip(
      message: 'Perfil',
      child: Semantics(
        label: 'Perfil',
        button: true,
        child: GestureDetector(
          onTap: () => context.push(AccountSettingsPage.routeName),
          child: settings.when(
            loading: () => SkeletonBox(
              width: size,
              height: size,
              borderRadius: size / 2,
              dark: true,
            ),
            error: (_, _) => _AvatarShell(
              size: size,
              child: Icon(
                Icons.person_outline_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                size: size * 0.55,
              ),
            ),
            data: (profile) {
              if (profile == null) {
                return _AvatarShell(
                  size: size,
                  child: Icon(
                    Icons.person_outline_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: size * 0.55,
                  ),
                );
              }
              final avatarUrl = profile.avatarUrl;
              if (avatarUrl == null || avatarUrl.isEmpty) {
                return _AvatarShell(
                  size: size,
                  child: _InitialsText(profile.name, size: size),
                );
              }

              return _AvatarShell(
                size: size,
                child: ClipOval(
                  child: avatarUrl.startsWith('asset:')
                      ? Image.asset(
                          avatarUrl.substring(6),
                          width: size,
                          height: size,
                          fit: BoxFit.cover,
                        )
                      : CachedNetworkImage(
                          imageUrl: avatarUrl,
                          width: size,
                          height: size,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) =>
                              _InitialsText(profile.name, size: size),
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AvatarShell extends StatelessWidget {
  const _AvatarShell({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _InitialsText extends StatelessWidget {
  const _InitialsText(this.name, {required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      nameInitials(name),
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: size * 0.37,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
