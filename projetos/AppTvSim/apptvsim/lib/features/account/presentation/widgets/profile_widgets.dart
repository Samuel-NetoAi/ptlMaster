import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/services/offline/offline_download_settings.dart';
import '../../../../app/theme/app_chrome_colors.dart';
import '../../../../app/theme/channel_appearance.dart';
import '../../../../app/widgets/initials_avatar.dart';
import '../../../auth/data/auth_repository.dart';
import '../../data/user_settings_repository.dart';

/// Cor de destaque do canal atual (anel do avatar, brilho do cabeçalho).
Color profileAccent(BuildContext context) =>
    (Theme.of(context).extension<ChannelAppearance>() ??
            ChannelAppearance.tvSimBrasil)
        .primary;

ImageProvider? profileImageProvider(String? url, {File? localFile}) {
  if (localFile != null) return FileImage(localFile);
  if (url == null || url.isEmpty) return null;
  if (url.startsWith('asset:')) return AssetImage(url.substring(6));
  return NetworkImage(url);
}

/// Avatar circular: foto ou iniciais, com anel opcional (perfil ativo).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    required this.size,
    this.avatarUrl,
    this.localFile,
    this.ringColor,
    this.busy = false,
  });

  final String name;
  final double size;
  final String? avatarUrl;
  final File? localFile;
  final Color? ringColor;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final image = profileImageProvider(avatarUrl, localFile: localFile);
    final ring = ringColor;
    final inner = ring == null ? size : size - 8;
    Widget avatar = SizedBox.square(
      dimension: inner,
      child: image == null
          ? CircleAvatar(
              backgroundColor: const Color(0xFF24272B),
              child: Text(
                nameInitials(name),
                style: TextStyle(
                  fontSize: inner * 0.34,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            )
          : CircleAvatar(
              backgroundColor: const Color(0xFF24272B),
              backgroundImage: image,
            ),
    );
    if (busy) {
      avatar = Stack(
        alignment: Alignment.center,
        children: [
          avatar,
          Container(
            width: inner,
            height: inner,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.45),
            ),
            child: const Center(
              child: SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (ring == null) return avatar;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        // Aro fino, com brilho discreto.
        border: Border.all(color: ring, width: 1),
        boxShadow: [
          BoxShadow(color: ring.withValues(alpha: 0.18), blurRadius: 10),
        ],
      ),
      child: Center(child: avatar),
    );
  }
}

/// Estrutura das páginas de configuração: voltar + título + corpo rolável.
class ProfileSubpageScaffold extends StatelessWidget {
  const ProfileSubpageScaffold({
    super.key,
    required this.title,
    required this.children,
    this.titleWidget,
  });

  final String title;
  final Widget? titleWidget;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppChromeColors.background(context),
      // Contraste da referência: cinza no topo descendo para o preto, com
      // um toque da cor do canal no canto.
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2C2E33), Color(0xFF17181B), Colors.black],
            stops: [0, 0.42, 0.85],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(1.1, -1.1),
              radius: 1.1,
              colors: [
                profileAccent(context).withValues(alpha: 0.08),
                Colors.transparent,
              ],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                SizedBox(
                  height: 64,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned(
                        left: 12,
                        child: IconButton(
                          key: const ValueKey('profile-subpage-back'),
                          tooltip: 'Voltar',
                          onPressed: () => context.pop(),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.08,
                            ),
                          ),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 64),
                        child:
                            titleWidget ??
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      12,
                      20,
                      32 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: children,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bloco único do menu, como na referência: fundo cinza, cantos suaves e
/// linhas separadas por divisórias finas.
class ProfileMenuGroup extends StatelessWidget {
  const ProfileMenuGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF24272B),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Linha do menu: rótulo forte e seta, sem ícone. Vai dentro de um
/// [ProfileMenuGroup].
class ProfileMenuTile extends StatelessWidget {
  const ProfileMenuTile({
    super.key,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Theme.of(context).colorScheme.error
        : Colors.white;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 68,
        child: Padding(
          padding: const EdgeInsets.only(left: 20, right: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 28,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Linha de liga/desliga compacta: rótulo leve e chave reduzida.
class ProfileSwitchRow extends StatelessWidget {
  const ProfileSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.75,
                alignment: Alignment.centerRight,
                child: Switch(
                  value: value,
                  activeThumbColor: Colors.black,
                  activeTrackColor: Colors.white,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bloco escuro arredondado que agrupa campos de uma página.
class ProfileSectionCard extends StatelessWidget {
  const ProfileSectionCard({super.key, required this.child, this.title});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      // Material (e não Container colorido): os SwitchListTile de dentro
      // precisam dele para pintar o toque.
      child: Material(
        color: const Color(0xFF24272B),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileField extends StatelessWidget {
  const ProfileField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.62),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

/// Decoração compacta dos campos das páginas de Perfil.
InputDecoration profileInputDecoration({String? hint, Widget? suffix}) =>
    InputDecoration(
      hintText: hint,
      suffixIcon: suffix,
      suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      isDense: true,
      filled: true,
      fillColor: const Color(0xFF181A1E),
      // Campos finos: sem contorno em repouso (o tema do app desenhava um),
      // altura de ~38 e cantos discretos.
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      hintStyle: TextStyle(
        color: Colors.white.withValues(alpha: 0.4),
        fontSize: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF737373)),
      ),
    );

class ProfilePasswordField extends StatelessWidget {
  const ProfilePasswordField({
    super.key,
    required this.label,
    required this.controller,
    required this.hintText,
    required this.obscureText,
    required this.onToggleObscure,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final bool obscureText;
  final VoidCallback onToggleObscure;

  @override
  Widget build(BuildContext context) {
    return ProfileField(
      label: label,
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        style: const TextStyle(fontSize: 14, color: Colors.white),
        decoration: profileInputDecoration(
          hint: hintText,
          suffix: IconButton(
            onPressed: onToggleObscure,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            icon: Icon(
              obscureText
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              size: 20,
              color: Colors.white70,
            ),
          ),
        ),
      ),
    );
  }
}

/// Botão principal branco das páginas de Perfil.
class ProfilePrimaryButton extends StatelessWidget {
  const ProfilePrimaryButton({
    super.key,
    required this.onPressed,
    required this.label,
  });

  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        disabledBackgroundColor: Colors.white24,
        minimumSize: const Size.fromHeight(36),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      child: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Confirmação com senha antes de remover a conta (exclusão definitiva).
/// Mantém o próprio controller: o diálogo pode sair de cena depois de a
/// sessão terminar e o rebuild não pode escutar um controller descartado.
class RemoveAccountDialog extends StatefulWidget {
  const RemoveAccountDialog({super.key});

  @override
  State<RemoveAccountDialog> createState() => _RemoveAccountDialogState();
}

class _RemoveAccountDialogState extends State<RemoveAccountDialog> {
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _error = 'Digite sua senha atual.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await UserSettingsRepository.instance.deleteAccount(
        currentPassword: password,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is AuthException
            ? e.message
            : 'Não foi possível remover a conta.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: cs.surface,
      title: Text('Remover conta?', style: TextStyle(color: cs.onSurface)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sua conta será desativada e seus dados pessoais (nome, '
            'e-mail, foto) removidos. Essa ação não pode ser desfeita. '
            'Confirme sua senha atual para continuar.',
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordController,
            obscureText: _obscure,
            autofocus: true,
            enabled: !_submitting,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Senha atual',
              errorText: _error,
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  'Remover',
                  style: TextStyle(
                    color: cs.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Preferências de download do aparelho; salvas na hora, sem servidor.
class DownloadPreferences extends StatefulWidget {
  const DownloadPreferences({super.key});

  @override
  State<DownloadPreferences> createState() => _DownloadPreferencesState();
}

class _DownloadPreferencesState extends State<DownloadPreferences> {
  static const _labels = {
    '480p': '480p · 0,7 GB/h',
    '720p': '720p · 1,4 GB/h',
    '1080p': '1080p · 2,3 GB/h',
  };
  String? _quality;
  bool _wifiOnly = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = OfflineDownloadSettings.instance;
    final quality = await settings.quality();
    final wifiOnly = await settings.wifiOnly();
    if (!mounted) return;
    setState(() {
      _quality = quality;
      _wifiOnly = wifiOnly;
    });
  }

  @override
  Widget build(BuildContext context) {
    final quality = _quality;
    if (quality == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileField(
          label: 'Qualidade de download',
          child: DropdownButtonFormField<String>(
            key: const ValueKey('download-quality-field'),
            isExpanded: true,
            isDense: true,
            initialValue: quality,
            dropdownColor: const Color(0xFF202327),
            style: const TextStyle(fontSize: 14, color: Colors.white),
            decoration: profileInputDecoration(),
            items: [
              for (final value in OfflineDownloadSettings.qualities)
                DropdownMenuItem(value: value, child: Text(_labels[value]!)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _quality = value);
              OfflineDownloadSettings.instance.setQuality(value);
            },
          ),
        ),
        const SizedBox(height: 10),
        ProfileSwitchRow(
          key: const ValueKey('download-wifi-only-switch'),
          label: 'Baixar só no Wi-Fi',
          value: _wifiOnly,
          onChanged: (value) {
            setState(() => _wifiOnly = value);
            OfflineDownloadSettings.instance.setWifiOnly(value);
          },
        ),
      ],
    );
  }
}
