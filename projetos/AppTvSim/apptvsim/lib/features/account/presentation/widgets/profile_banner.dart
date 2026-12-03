import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../../../app/services/saved_accounts.dart';
import '../../../../app/services/active_account_profile.dart';
import '../../../../app/services/session_service.dart';
import '../../../../app/services/session_scope.dart';
import '../../../../app/widgets/app_bottom_sheet.dart';

/// Fundos animados do topo do Perfil. Cada opção leva o nome do elemento
/// principal do vídeo.
enum ProfileBannerStyle {
  ondasVerdes('ondas_verdes', 'Ondas verdes'),
  sedaVerde('seda_verde', 'Seda verde'),
  feixesDeLuz('feixes_de_luz', 'Feixes de luz'),
  ondasDouradas('ondas_douradas', 'Ondas douradas');

  const ProfileBannerStyle(this.id, this.label);

  final String id;
  final String label;

  String get video => 'assets/videos/profile_banners/$id.mp4';
  String get poster => 'assets/videos/profile_banners/$id.jpg';

  static ProfileBannerStyle fromId(String? id) => values.firstWhere(
    (style) => style.id == id,
    orElse: () => ProfileBannerStyle.ondasVerdes,
  );
}

/// Escolha guardada no aparelho, por conta (cada perfil tem o seu banner).
class ProfileBannerController extends AsyncNotifier<ProfileBannerStyle> {
  static const _prefix = 'profile_banner_v1';

  static Future<String> _key() async =>
      '${_prefix}_${await SavedAccounts.currentKey() ?? 'default'}${ActiveAccountProfile.suffix(await SharedPreferences.getInstance())}';

  @override
  Future<ProfileBannerStyle> build() async {
    ref.watch(sessionScopeProvider);
    final prefs = await SharedPreferences.getInstance();
    return ProfileBannerStyle.fromId(prefs.getString(await _key()));
  }

  Future<void> select(ProfileBannerStyle style) async {
    final revision = SessionService.instance.revision;
    final key = await _key();
    final prefs = await SharedPreferences.getInstance();
    if (!SessionService.instance.isCurrent(revision) || !ref.mounted) return;
    await prefs.setString(key, style.id);
    if (SessionService.instance.isCurrent(revision) && ref.mounted) {
      state = AsyncData(style);
    }
  }
}

final profileBannerProvider =
    AsyncNotifierProvider<ProfileBannerController, ProfileBannerStyle>(
      ProfileBannerController.new,
    );

/// Vídeo em loop, mudo, sobre o primeiro quadro (que aparece enquanto o
/// vídeo carrega ou se ele falhar). Só toca com a aba visível.
class ProfileBannerMedia extends StatefulWidget {
  const ProfileBannerMedia({
    super.key,
    required this.style,
    this.active = true,
  });

  final ProfileBannerStyle style;
  final bool active;

  /// Testes de widget não têm player nativo: lá fica só o quadro.
  static bool enableVideo = true;

  @override
  State<ProfileBannerMedia> createState() => _ProfileBannerMediaState();
}

class _ProfileBannerMediaState extends State<ProfileBannerMedia> {
  VideoPlayerController? _controller;
  bool _ready = false;
  ValueListenable<TickerModeData>? _tickerMode;

  bool get _shouldPlay => widget.active && (_tickerMode?.value.enabled ?? true);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = TickerMode.getValuesNotifier(context);
    if (!identical(notifier, _tickerMode)) {
      _tickerMode?.removeListener(_syncPlayback);
      _tickerMode = notifier..addListener(_syncPlayback);
      _syncPlayback();
    }
  }

  @override
  void didUpdateWidget(ProfileBannerMedia old) {
    super.didUpdateWidget(old);
    if (old.style != widget.style) {
      _disposeController();
      _load();
    } else if (old.active != widget.active) {
      _syncPlayback();
    }
  }

  Future<void> _load() async {
    if (!ProfileBannerMedia.enableVideo) return;
    final controller = VideoPlayerController.asset(
      widget.style.video,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    _ready = false;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted || _controller != controller) return;
      setState(() => _ready = true);
      _syncPlayback();
    } catch (_) {
      // Fica o quadro estático.
    }
  }

  void _syncPlayback() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    if (_shouldPlay) {
      unawaited(controller.play());
    } else {
      unawaited(controller.pause());
    }
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    _ready = false;
    if (controller != null) unawaited(controller.dispose());
  }

  @override
  void dispose() {
    _tickerMode?.removeListener(_syncPlayback);
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          widget.style.poster,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
        if (controller != null)
          AnimatedOpacity(
            opacity: _ready ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: _ready
                ? FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: controller.value.size.width,
                      height: controller.value.size.height,
                      child: VideoPlayer(controller),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// Banner do topo do Perfil: vídeo à direita do avatar, esmaecendo para o
/// fundo, com o lápis de edição no canto.
class ProfileBanner extends ConsumerWidget {
  const ProfileBanner({super.key, required this.child, this.active = true});

  /// Avatar e nome, por cima do vídeo.
  final Widget child;
  final bool active;

  static const height = 136.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style =
        ref.watch(profileBannerProvider).value ??
        ProfileBannerStyle.ondasVerdes;
    return SizedBox(
      key: const ValueKey('profile-banner'),
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            left: 64,
            child: IgnorePointer(
              child: ShaderMask(
                // Some para a esquerda (atrás do avatar) e nas bordas de
                // cima e de baixo, sem recorte visível.
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  colors: [Colors.transparent, Colors.black],
                  stops: [0, 0.45],
                ).createShader(rect),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black,
                      Colors.black,
                      Colors.transparent,
                    ],
                    stops: [0, 0.18, 0.78, 1],
                  ).createShader(rect),
                  child: ProfileBannerMedia(
                    key: ValueKey('profile-banner-${style.id}'),
                    style: style,
                    active: active,
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            left: 18,
            right: 18,
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
          Positioned(
            right: 10,
            bottom: 4,
            child: IconButton(
              key: const ValueKey('profile-banner-edit'),
              tooltip: 'Editar banner',
              onPressed: () => showProfileBannerPicker(context),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black.withValues(alpha: 0.45),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                minimumSize: const Size(36, 36),
                fixedSize: const Size(36, 36),
                padding: EdgeInsets.zero,
              ),
              color: Colors.white,
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opções do banner: uma miniatura por vídeo, com o nome do elemento.
Future<void> showProfileBannerPicker(BuildContext context) {
  return showAppBottomSheet<void>(
    context,
    (context) => AppBottomSheetShell(
      key: const ValueKey('profile-banner-picker'),
      header: const Text(
        'Banner do perfil',
        style: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: const _BannerOptions(),
    ),
  );
}

class _BannerOptions extends ConsumerWidget {
  const _BannerOptions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(profileBannerProvider).value;
    return GridView.count(
      shrinkWrap: true,
      crossAxisCount: 2,
      mainAxisSpacing: 14,
      crossAxisSpacing: 12,
      childAspectRatio: 1.8,
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        for (final style in ProfileBannerStyle.values)
          _BannerOption(
            style: style,
            selected: style == selected,
            onTap: () {
              unawaited(ref.read(profileBannerProvider.notifier).select(style));
              Navigator.of(context).pop();
            },
          ),
      ],
    );
  }
}

class _BannerOption extends StatelessWidget {
  const _BannerOption({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final ProfileBannerStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: style.label,
      child: InkWell(
        key: ValueKey('profile-banner-option-${style.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.12),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(style.poster, fit: BoxFit.cover),
                    if (selected)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              style.label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: selected ? 1 : 0.75),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
