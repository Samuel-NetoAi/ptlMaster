import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/services/account_switcher.dart';
import '../../../../app/services/active_account_profile.dart';
import '../../../../app/services/login_preferences.dart';
import '../../../../app/services/offline/offline_downloads.dart';
import '../../data/account_profiles_repository.dart';
import '../../../home/presentation/pages/main_shell_page.dart';
import '../../../../app/theme/channel_appearance.dart';
import '../../../../app/widgets/app_bottom_sheet.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../home/presentation/pages/watchlist_page.dart';
import '../../../legal/presentation/pages/privacy_policy_page.dart';
import '../../../legal/presentation/pages/terms_of_use_page.dart';
import '../../data/models/user_settings.dart';
import '../../data/user_settings_repository.dart';
import '../providers/user_settings_providers.dart';
import '../widgets/profile_widgets.dart';

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

Future<void> _selectProfile(
  BuildContext context,
  AccountProfile profile,
) async {
  AccountSwitcher.busy.value = 'Abrindo ${profile.name}…';
  try {
    await AccountProfilesRepository.instance.activate(profile);
    if (context.mounted) context.go(MainShellPage.routeName);
  } catch (_) {
    if (context.mounted) _snack(context, 'Não foi possível trocar de perfil.');
  } finally {
    AccountSwitcher.busy.value = null;
  }
}

Future<void> _editProfile(
  BuildContext context,
  WidgetRef ref, {
  AccountProfile? profile,
}) async {
  final result = await showDialog<AccountProfile>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProfileNameDialog(profile: profile),
  );
  if (result == null || !context.mounted) return;
  ref.invalidate(accountProfilesProvider);
  ref.invalidate(userSettingsProvider);
  if (profile == null) await _selectProfile(context, result);
}

class _ProfileNameDialog extends StatefulWidget {
  const _ProfileNameDialog({this.profile});
  final AccountProfile? profile;
  @override
  State<_ProfileNameDialog> createState() => _ProfileNameDialogState();
}

class _ProfileNameDialogState extends State<_ProfileNameDialog> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  bool _saving = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (_saving || name.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile = await AccountProfilesRepository.instance.save(
        name,
        id: widget.profile?.id,
      );
      if (mounted) Navigator.of(context).pop(profile);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Não foi possível salvar o perfil. Tente novamente.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.profile == null ? 'Criar perfil' : 'Editar perfil'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('profile-name-input'),
            controller: _name,
            autofocus: true,
            maxLength: 120,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: 'Nome do perfil',
              errorText: _error,
            ),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Salvando…' : 'Salvar'),
        ),
      ],
    ),
  );
}

// ─── Menu (engrenagem do Perfil) ─────────────────────────────────────────────

class ProfileSettingsPage extends ConsumerWidget {
  const ProfileSettingsPage({super.key});

  static const routeName = '/settings/menu';

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sair desta conta?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('profile-logout-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    AccountSwitcher.busy.value = 'Saindo…';
    try {
      await UserSettingsRepository.instance.logout();
    } finally {
      AccountSwitcher.busy.value = null;
    }
    if (context.mounted) context.go(LoginPage.routeName);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userSettingsProvider).value;
    final appearance =
        Theme.of(context).extension<ChannelAppearance>() ??
        ChannelAppearance.tvSimBrasil;
    return ProfileSubpageScaffold(
      key: const ValueKey('profile-settings-page'),
      title: 'Configurações',
      titleWidget: SizedBox(
        height: 30,
        child: appearance.logoSource.startsWith('http')
            ? Image.network(appearance.logoSource, fit: BoxFit.contain)
            : Image.asset(appearance.logoSource, fit: BoxFit.contain),
      ),
      children: [
        const SizedBox(height: 8),
        _AccountsRow(profile: profile),
        const SizedBox(height: 32),
        if (ref.watch(accountProfilesProvider).error
            is! AccountProfilesUnavailable)
          Center(
            child: FilledButton(
              key: const ValueKey('profile-manage-accounts'),
              onPressed: () => context.push(ManageProfilesPage.routeName),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Gerenciar perfis'),
            ),
          ),
        const SizedBox(height: 26),
        ProfileMenuGroup(
          children: [
            ProfileMenuTile(
              key: const ValueKey('profile-menu-account'),
              label: 'Minha conta',
              onTap: () => context.push(MyAccountPage.routeName),
            ),
            ProfileMenuTile(
              key: const ValueKey('profile-menu-preferences'),
              label: 'Configurações',
              onTap: () => context.push(AppPreferencesPage.routeName),
            ),
            ProfileMenuTile(
              key: const ValueKey('profile-menu-downloads'),
              label: 'Downloads',
              onTap: () => context.push(DownloadsSettingsPage.routeName),
            ),
            ProfileMenuTile(
              key: const ValueKey('profile-menu-about'),
              label: 'Sobre a TV SIM',
              onTap: () => context.push(AboutPage.routeName),
            ),
            ProfileMenuTile(
              key: const ValueKey('profile-menu-logout'),
              label: 'Sair',
              onTap: () => _logout(context),
            ),
          ],
        ),
      ],
    );
  }
}

/// Profiles belonging to the current authenticated account.
class _AccountsRow extends ConsumerWidget {
  const _AccountsRow({required this.profile});
  final UserSettings? profile;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(accountProfilesProvider);
    return profiles.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Column(
        children: [
          if (error is AccountProfilesUnavailable && profile != null)
            _AccountBubble(
              name: profile!.name,
              avatarUrl: profile!.avatarUrl,
              ringColor: profileAccent(context),
              onTap: () => context.go(MainShellPage.routeName),
            ),
          Text(
            error is AccountProfilesUnavailable
                ? AccountProfilesUnavailable.message
                : 'Não foi possível carregar os perfis.',
            style: const TextStyle(color: Colors.white70),
          ),
          TextButton(
            onPressed: () => ref.invalidate(accountProfilesProvider),
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
      data: (items) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items)
                  _AccountBubble(
                    key: ValueKey('profile-account-${item.id}'),
                    name: item.name,
                    avatarUrl: item.avatarUrl,
                    ringColor:
                        (item.id == profile?.profileId ||
                            (profile?.profileId == null && item.isPrimary))
                        ? profileAccent(context)
                        : null,
                    onTap: () => _selectProfile(context, item),
                  ),
                _AccountBubble(
                  key: const ValueKey('profile-account-add'),
                  name: '',
                  isAdd: true,
                  onTap: () => _editProfile(context, ref),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountBubble extends StatelessWidget {
  const _AccountBubble({
    super.key,
    required this.name,
    required this.onTap,
    this.avatarUrl,
    this.ringColor,
    this.isAdd = false,
  });

  final String name;
  final String? avatarUrl;
  final Color? ringColor;
  final bool isAdd;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const size = 92.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: SizedBox(
        width: size + 6,
        child: Column(
          children: [
            Semantics(
              button: true,
              label: isAdd ? 'Criar perfil' : name,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: isAdd
                    ? Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      )
                    : ProfileAvatar(
                        name: name,
                        avatarUrl: avatarUrl,
                        size: size,
                        ringColor: ringColor,
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              // Como na referência, o "+" não tem legenda.
              isAdd ? '' : name.split(' ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: isAdd ? 0.6 : 0.95),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Gerenciar perfis ────────────────────────────────────────────────────────

class ManageProfilesPage extends ConsumerStatefulWidget {
  const ManageProfilesPage({super.key});

  static const routeName = '/settings/profiles';

  @override
  ConsumerState<ManageProfilesPage> createState() => _ManageProfilesPageState();
}

class _ManageProfilesPageState extends ConsumerState<ManageProfilesPage> {
  bool _removing = false;
  Future<void> _remove(AccountProfile profile, List<AccountProfile> all) async {
    if (_removing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remover o perfil ${profile.name}?'),
        content: const Text(
          'O histórico e os favoritos deste perfil serão removidos. A conta permanece ativa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removing = true);
    try {
      await AccountProfilesRepository.instance.remove(profile.id);
      if (await ActiveAccountProfile.id() == profile.id) {
        await AccountProfilesRepository.instance.activate(
          all.firstWhere((p) => p.isPrimary),
        );
      }
      await OfflineDownloads.instance.deleteProfileFiles(profile.id);
      if (!mounted) return;
      ref.invalidate(accountProfilesProvider);
      ref.invalidate(userSettingsProvider);
    } catch (_) {
      if (mounted) {
        _snack(context, 'Não foi possível concluir a remoção do perfil.');
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(accountProfilesProvider);
    final current = ref.watch(userSettingsProvider).value?.profileId;
    return ProfileSubpageScaffold(
      key: const ValueKey('manage-profiles-page'),
      title: 'Gerenciar perfis',
      children: [
        ...profiles.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (error, _) => [
            Text(
              error is AccountProfilesUnavailable
                  ? AccountProfilesUnavailable.message
                  : 'Não foi possível carregar os perfis.',
            ),
            TextButton(
              onPressed: () => ref.invalidate(accountProfilesProvider),
              child: const Text('Tentar novamente'),
            ),
          ],
          data: (items) => [
            for (final item in items)
              _ManageRow(
                key: ValueKey('manage-profile-${item.id}'),
                name: item.name,
                email: item.id == current
                    ? 'Em uso'
                    : item.isPrimary
                    ? 'Principal'
                    : '',
                avatarUrl: item.avatarUrl,
                onTap: _removing ? null : () => _selectProfile(context, item),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Editar perfil',
                      onPressed: _removing
                          ? null
                          : () => _editProfile(context, ref, profile: item),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: Colors.white70,
                      ),
                    ),
                    if (!item.isPrimary)
                      IconButton(
                        tooltip: 'Remover perfil',
                        onPressed: _removing
                            ? null
                            : () => _remove(item, items),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white70,
                        ),
                      ),
                  ],
                ),
              ),
            _ManageRow(
              key: const ValueKey('manage-profile-add'),
              name: 'Criar perfil',
              email: '',
              isAdd: true,
              onTap: _removing ? null : () => _editProfile(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}

class _ManageRow extends StatelessWidget {
  const _ManageRow({
    super.key,
    required this.name,
    required this.email,
    this.avatarUrl,
    this.trailing,
    this.onTap,
    this.isAdd = false,
  });

  final String name;
  final String email;
  final String? avatarUrl;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: const Color(0xFF15181B),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                isAdd
                    ? Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                        ),
                      )
                    : ProfileAvatar(name: name, avatarUrl: avatarUrl, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Minha conta ─────────────────────────────────────────────────────────────

class MyAccountPage extends ConsumerStatefulWidget {
  const MyAccountPage({super.key});

  static const routeName = '/settings/account';

  @override
  ConsumerState<MyAccountPage> createState() => _MyAccountPageState();
}

class _MyAccountPageState extends ConsumerState<MyAccountPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _hydrated = false;
  bool _saving = false;
  bool _savingPassword = false;
  bool _uploading = false;
  File? _pendingAvatar;
  bool _showCurrent = false;
  bool _showNew = false;
  bool _showConfirm = false;
  String? _passwordMessage;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _hydrate(UserSettings profile) {
    if (_hydrated) return;
    _name.text = profile.name;
    _email.text = profile.email;
    _hydrated = true;
  }

  Future<void> _save(UserSettings profile) async {
    setState(() => _saving = true);
    await ref
        .read(userSettingsProvider.notifier)
        .saveProfile(
          name: _name.text.trim(),
          email: _email.text.trim(),
          preferredLanguage: profile.preferredLanguage,
          defaultQuality: profile.defaultQuality,
          autoplayEnabled: profile.autoplayEnabled,
          avatarUrl: profile.avatarUrl,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    final result = ref.read(userSettingsProvider);
    _snack(
      context,
      result.hasError ? 'Não foi possível salvar.' : 'Dados salvos.',
    );
  }

  Future<void> _pickAvatar() async {
    if (_uploading) return;
    final source = await showAppBottomSheet<ImageSource>(
      context,
      (sheetContext) => AppBottomSheetShell(
        header: const Text(
          'Foto de perfil',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_camera_rounded,
                color: Colors.white,
              ),
              title: const Text(
                'Tirar foto',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_rounded,
                color: Colors.white,
              ),
              title: const Text(
                'Escolher da galeria',
                style: TextStyle(color: Colors.white),
              ),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    XFile? picked;
    try {
      // Redimensiona no aparelho: abaixo do limite de 5 MB do backend.
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
    } catch (_) {
      if (mounted) {
        _snack(context, 'Não foi possível acessar a câmera/galeria.');
      }
      return;
    }
    if (picked == null || !mounted) return;
    final file = File(picked.path);
    setState(() {
      _pendingAvatar = file;
      _uploading = true;
    });
    await ref.read(userSettingsProvider.notifier).updateAvatar(file);
    if (!mounted) return;
    final result = ref.read(userSettingsProvider);
    setState(() {
      _pendingAvatar = null;
      _uploading = false;
    });
    _snack(
      context,
      result.hasError ? result.error.toString() : 'Foto de perfil atualizada.',
    );
  }

  Future<void> _changePassword() async {
    setState(() {
      _savingPassword = true;
      _passwordMessage = null;
    });
    try {
      await UserSettingsRepository.instance.updatePassword(
        currentPassword: _currentPassword.text,
        password: _newPassword.text,
        passwordConfirmation: _confirmPassword.text,
      );
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      _passwordMessage = 'Senha alterada com sucesso.';
    } catch (e) {
      _passwordMessage = e.toString();
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _removeAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const RemoveAccountDialog(),
    );
    if (confirmed == true && mounted) context.go(LoginPage.routeName);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(userSettingsProvider);
    final profile = settings.value;
    if (profile == null) {
      return ProfileSubpageScaffold(
        title: 'Minha conta',
        children: [
          if (settings.isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            ProfileSectionCard(
              child: Column(
                children: [
                  const Text(
                    'Não foi possível carregar sua conta.',
                    style: TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  ProfilePrimaryButton(
                    onPressed: () => ref.invalidate(userSettingsProvider),
                    label: 'Tentar novamente',
                  ),
                ],
              ),
            ),
        ],
      );
    }
    _hydrate(profile);
    return ProfileSubpageScaffold(
      key: const ValueKey('my-account-page'),
      title: 'Minha conta',
      children: [
        Center(
          child: Tooltip(
            message: 'Editar foto do perfil',
            child: InkWell(
              key: const ValueKey('my-account-avatar'),
              customBorder: const CircleBorder(),
              onTap: _pickAvatar,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ProfileAvatar(
                    name: profile.name,
                    avatarUrl: profile.avatarUrl,
                    localFile: _pendingAvatar,
                    busy: _uploading,
                    size: 112,
                    ringColor: Colors.white.withValues(alpha: 0.18),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 4,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        ProfileSectionCard(
          title: 'Dados pessoais',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfileField(
                label: 'Nome',
                child: TextField(
                  key: const ValueKey('my-account-name'),
                  controller: _name,
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  decoration: profileInputDecoration(hint: 'Seu nome'),
                ),
              ),
              const SizedBox(height: 14),
              ProfileField(
                label: 'E-mail',
                child: TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  decoration: profileInputDecoration(
                    hint: 'seuemail@dominio.com',
                  ),
                ),
              ),
              const SizedBox(height: 18),
              ProfilePrimaryButton(
                onPressed: _saving ? null : () => _save(profile),
                label: _saving ? 'Salvando...' : 'Salvar',
              ),
            ],
          ),
        ),
        ProfileSectionCard(
          title: 'Alterar senha',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfilePasswordField(
                label: 'Senha atual',
                controller: _currentPassword,
                hintText: 'Digite sua senha atual',
                obscureText: !_showCurrent,
                onToggleObscure: () =>
                    setState(() => _showCurrent = !_showCurrent),
              ),
              const SizedBox(height: 14),
              ProfilePasswordField(
                label: 'Nova senha',
                controller: _newPassword,
                hintText: 'Digite a nova senha',
                obscureText: !_showNew,
                onToggleObscure: () => setState(() => _showNew = !_showNew),
              ),
              const SizedBox(height: 14),
              ProfilePasswordField(
                label: 'Confirmar nova senha',
                controller: _confirmPassword,
                hintText: 'Confirme a nova senha',
                obscureText: !_showConfirm,
                onToggleObscure: () =>
                    setState(() => _showConfirm = !_showConfirm),
              ),
              if (_passwordMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _passwordMessage!,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
              const SizedBox(height: 18),
              ProfilePrimaryButton(
                onPressed: _savingPassword ? null : _changePassword,
                label: _savingPassword ? 'Salvando...' : 'Trocar senha',
              ),
            ],
          ),
        ),
        TextButton.icon(
          key: const ValueKey('my-account-remove'),
          onPressed: _removeAccount,
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          label: const Text('Remover conta'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }
}

// ─── Configurações (preferências de reprodução) ─────────────────────────────

class AppPreferencesPage extends ConsumerStatefulWidget {
  const AppPreferencesPage({super.key});

  static const routeName = '/settings/preferences';

  @override
  ConsumerState<AppPreferencesPage> createState() => _AppPreferencesPageState();
}

class _AppPreferencesPageState extends ConsumerState<AppPreferencesPage> {
  static const _languages = {
    'pt-BR': 'Português (Brasil)',
    'en-US': 'English',
    'es-ES': 'Español',
  };
  // Mesmas opções aceitas pela API (UserSettingsController).
  static const _qualities = {
    'auto': 'Automática',
    '480p': '480p',
    '720p': '720p',
    '1080p': '1080p',
  };

  String? _language;
  String? _quality;
  bool? _autoplay;
  bool _saving = false;
  bool? _rememberEmail;
  @override
  void initState() {
    super.initState();
    LoginPreferences.enabled().then((value) {
      if (mounted) setState(() => _rememberEmail = value);
    });
  }

  Future<void> _save(UserSettings profile) async {
    setState(() => _saving = true);
    await ref
        .read(userSettingsProvider.notifier)
        .saveProfile(
          name: profile.name,
          email: profile.email,
          preferredLanguage: _language ?? profile.preferredLanguage,
          defaultQuality: _quality ?? profile.defaultQuality,
          autoplayEnabled: _autoplay ?? profile.autoplayEnabled,
          avatarUrl: profile.avatarUrl,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    final result = ref.read(userSettingsProvider);
    _snack(
      context,
      result.hasError ? 'Não foi possível salvar.' : 'Configurações salvas.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(userSettingsProvider);
    final profile = settings.value;
    if (profile == null) {
      return ProfileSubpageScaffold(
        title: 'Configurações',
        children: [
          if (settings.isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            ProfilePrimaryButton(
              onPressed: () => ref.invalidate(userSettingsProvider),
              label: 'Tentar novamente',
            ),
        ],
      );
    }
    final language =
        _languages.containsKey(_language ?? profile.preferredLanguage)
        ? (_language ?? profile.preferredLanguage)
        : 'pt-BR';
    final quality = _qualities.containsKey(_quality ?? profile.defaultQuality)
        ? (_quality ?? profile.defaultQuality)
        : 'auto';
    final autoplay = _autoplay ?? profile.autoplayEnabled;
    final changed =
        language != profile.preferredLanguage ||
        quality != profile.defaultQuality ||
        autoplay != profile.autoplayEnabled;
    return ProfileSubpageScaffold(
      key: const ValueKey('app-preferences-page'),
      title: 'Configurações',
      children: [
        ProfileSectionCard(
          title: 'Reprodução',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfileField(
                label: 'Qualidade padrão',
                child: DropdownButtonFormField<String>(
                  key: const ValueKey('preferences-quality'),
                  isExpanded: true,
                  isDense: true,
                  initialValue: quality,
                  dropdownColor: const Color(0xFF202327),
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  decoration: profileInputDecoration(),
                  items: [
                    for (final entry in _qualities.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) => setState(() => _quality = value),
                ),
              ),
              const SizedBox(height: 8),
              ProfileSwitchRow(
                key: const ValueKey('preferences-autoplay'),
                label: 'Reproduzir próximo episódio',
                value: autoplay,
                onChanged: (value) => setState(() => _autoplay = value),
              ),
            ],
          ),
        ),
        ProfileSectionCard(
          title: 'Login neste aparelho',
          child: ProfileSwitchRow(
            label: 'Lembrar e-mail',
            value: _rememberEmail ?? false,
            onChanged: (value) async {
              if (_rememberEmail == null) return;
              await LoginPreferences.setEnabled(value, email: profile.email);
              if (mounted) setState(() => _rememberEmail = value);
            },
          ),
        ),
        ProfileSectionCard(
          title: 'Idioma',
          child: DropdownButtonFormField<String>(
            key: const ValueKey('preferences-language'),
            isExpanded: true,
            isDense: true,
            initialValue: language,
            dropdownColor: const Color(0xFF202327),
            style: const TextStyle(fontSize: 14, color: Colors.white),
            decoration: profileInputDecoration(),
            items: [
              for (final entry in _languages.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _language = value),
          ),
        ),
        ProfilePrimaryButton(
          onPressed: _saving || !changed ? null : () => _save(profile),
          label: _saving ? 'Salvando...' : 'Salvar',
        ),
      ],
    );
  }
}

// ─── Downloads ───────────────────────────────────────────────────────────────

class DownloadsSettingsPage extends StatelessWidget {
  const DownloadsSettingsPage({super.key});

  static const routeName = '/settings/downloads';

  @override
  Widget build(BuildContext context) {
    return const ProfileSubpageScaffold(
      key: ValueKey('downloads-settings-page'),
      title: 'Downloads',
      children: [
        ProfileSectionCard(child: DownloadPreferences()),
        SizedBox(height: 8),
        DownloadsLibrarySection(),
      ],
    );
  }
}

// ─── Sobre ───────────────────────────────────────────────────────────────────

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const routeName = '/settings/about';

  @override
  Widget build(BuildContext context) {
    return ProfileSubpageScaffold(
      key: const ValueKey('about-page'),
      title: 'Sobre a TV SIM',
      children: [
        ProfileSectionCard(
          child: Text(
            'A TV SIM Brasil reúne programas, séries, Shorts e a programação '
            'ao vivo dos nossos canais em um só lugar.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 15,
              height: 1.4,
            ),
          ),
        ),
        ProfileMenuGroup(
          children: [
            ProfileMenuTile(
              label: 'Termos de uso',
              onTap: () => context.push(TermsOfUsePage.routeName),
            ),
            ProfileMenuTile(
              label: 'Política de privacidade',
              onTap: () => context.push(PrivacyPolicyPage.routeName),
            ),
          ],
        ),
      ],
    );
  }
}
