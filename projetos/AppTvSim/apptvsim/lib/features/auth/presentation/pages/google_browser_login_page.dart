import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_router.dart';
import '../../../../app/services/post_auth_navigation.dart';
import '../../../account/presentation/providers/user_settings_providers.dart';
import '../../data/auth_repository.dart';
import '../../data/google_browser_auth.dart';
import '../../data/launcher_profile_store.dart';

class GoogleBrowserLoginPage extends ConsumerStatefulWidget {
  const GoogleBrowserLoginPage({super.key, this.flow});
  final GoogleBrowserAuth? flow;
  static const routeName = '/login/google';

  @override
  ConsumerState<GoogleBrowserLoginPage> createState() =>
      _GoogleBrowserLoginPageState();
}

class _GoogleBrowserLoginPageState extends ConsumerState<GoogleBrowserLoginPage>
    with WidgetsBindingObserver {
  GoogleBrowserAuth get _flow => widget.flow ?? GoogleBrowserAuth.instance;
  final _code = TextEditingController();
  PendingGoogleLogin? _pending;
  Timer? _timer;
  bool _working = false;
  bool _linkRequired = false;
  bool _terminal = false;
  bool _finishing = false;
  bool _disposed = false;
  bool _sendingCode = false;
  String _message = 'Abrindo o login seguro do Google…';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    if (_working) return;
    _working = true;
    try {
      GoogleBrowserAuth.returnRequested = false;
      _pending = await _flow.restore() ?? await _flow.start();
      _message = 'Conclua o login no navegador e volte ao TV Sim.';
      _terminal = false;
      _linkRequired = false;
    } on GoogleBrowserFailure catch (e) {
      _message = e.message;
      _terminal = true;
    } catch (_) {
      _message = 'Não foi possível iniciar o login. Tente novamente.';
      _terminal = true;
    } finally {
      _working = false;
      if (mounted) setState(() {});
    }
    _schedule();
  }

  bool get _active =>
      !_disposed &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  void _schedule() {
    _timer?.cancel();
    if (_active &&
        !_terminal &&
        !_linkRequired &&
        !_finishing &&
        _pending != null) {
      _timer = Timer(const Duration(seconds: 3), () => unawaited(_poll()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_poll());
    } else {
      _timer?.cancel();
    }
  }

  Future<void> _poll({String? linkCode}) async {
    if (_working ||
        !_active ||
        _terminal ||
        _finishing ||
        _pending == null ||
        (_linkRequired && linkCode == null)) {
      return;
    }
    _working = true;
    try {
      final data = await _flow.complete(_pending!, linkCode: linkCode);
      if (!mounted) return;
      if (data != null) {
        _finishing = true;
        await AuthRepository.instance.saveGoogleBrowserSession(data);
        final user = data['user'] as Map<String, dynamic>;
        await LauncherProfileStore.instance.beginAuthenticatedSession(
          user['email'] as String,
        );
        await _flow.store.clear();
        AppRouter.authNotifier.setAuthenticated(true);
        _flow.acknowledgeCompletion(_pending!);
        if (!mounted) return;
        ref.invalidate(userSettingsProvider);
        await navigateAfterAuth(context);
      }
    } on GoogleBrowserFailure catch (e) {
      if (!mounted) return;
      _message = e.message;
      if (e.code == 'GOOGLE_LINK_REQUIRED') {
        _linkRequired = true;
      } else if (!e.retryable && e.code != 'GOOGLE_LINK_CODE_INVALID') {
        _terminal = true;
        await _flow.store.clear();
      }
    } catch (_) {
      if (!mounted) return;
      _finishing = false;
      _terminal = true;
      _message =
          'Não foi possível salvar sua sessão. Inicie o login novamente.';
      await _flow.store.clear();
    } finally {
      _working = false;
      if (mounted) setState(() {});
      _schedule();
    }
  }

  Future<void> _sendCode() async {
    if (_pending == null || _sendingCode) return;
    setState(() => _sendingCode = true);
    try {
      await _flow.sendLinkCode(_pending!);
      _message = 'Enviamos um código ao e-mail da sua conta. Digite-o abaixo.';
    } on GoogleBrowserFailure catch (e) {
      _message = e.message;
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _cancel({bool leave = true}) async {
    _timer?.cancel();
    _terminal = true;
    final pending = _pending;
    if (pending != null) await _flow.cancel(pending);
    _pending = null;
    if (leave && mounted) context.go('/login');
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && !_finishing && !_working) unawaited(_cancel());
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Entrar com Google'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _working ? null : () => _cancel(),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_terminal && !_linkRequired)
                  const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 24),
                Text(_message, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                if (_linkRequired && !_terminal) ...[
                  OutlinedButton(
                    onPressed: _sendingCode ? null : _sendCode,
                    child: Text(
                      _sendingCode
                          ? 'Enviando…'
                          : 'Enviar código de confirmação',
                    ),
                  ),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Código recebido por e-mail',
                    ),
                  ),
                  FilledButton(
                    onPressed: _working
                        ? null
                        : () => _poll(linkCode: _code.text.trim()),
                    child: const Text('Confirmar e entrar'),
                  ),
                ],
                if (_terminal)
                  FilledButton(
                    onPressed: _working
                        ? null
                        : () async {
                            await _cancel(leave: false);
                            if (mounted) await _initialize();
                          },
                    child: const Text('Tentar novamente'),
                  ),
                if (!_terminal && !_linkRequired)
                  OutlinedButton(
                    onPressed: _working ? null : _poll,
                    child: const Text('Já concluí no navegador'),
                  ),
                TextButton(
                  onPressed: _working ? null : () => _cancel(),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
