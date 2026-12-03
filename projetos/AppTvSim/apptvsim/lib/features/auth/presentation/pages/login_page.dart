import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/channel_availability.dart';
import '../../../../app/network/api_config.dart';
import '../../../../app/router/app_router.dart';
import '../../../../app/services/post_auth_navigation.dart';
import '../../../account/presentation/providers/user_settings_providers.dart';
import '../../../../app/services/login_preferences.dart';
import 'package:flutter/services.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/data/launcher_profile_store.dart';
import '../../../auth/data/social_sign_in.dart';
import '../auth_action_runner.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/auth_hero_back_button.dart';
import '../widgets/auth_hero_scaffold.dart';
import '../widgets/auth_social_button.dart';
import '../widgets/auth_submit_button.dart';
import '../widgets/auth_text_field.dart';
import 'google_browser_login_page.dart';
import 'register_page.dart';
import 'reset_password_page.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  static const routeName = '/login';

  /// E-mail a preencher na próxima abertura (conta do aparelho cuja sessão
  /// expirou). Consumido uma vez.
  static String? prefillEmail;

  @override
  Widget build(BuildContext context) {
    return const AuthHeroScaffold(
      heroLeading: ChannelAvailability.partnerSelectionEnabled
          ? AuthHeroBackButton()
          : null,
      heroCinematic: true,
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: _LoginPanel(),
      ),
    );
  }
}

class _LoginPanel extends ConsumerStatefulWidget {
  const _LoginPanel();

  @override
  ConsumerState<_LoginPanel> createState() => _LoginPanelState();
}

class _LoginPanelState extends ConsumerState<_LoginPanel>
    with AuthActionRunner<_LoginPanel> {
  bool _obscurePassword = true;
  bool _loading = false;
  bool _rememberEmail = false;
  String? _error;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final prefill = LoginPage.prefillEmail;
    LoginPage.prefillEmail = null;
    if (prefill != null) _emailController.text = prefill;
    _loadRememberedEmail();
  }

  Future<void> _loadRememberedEmail() async {
    final enabled = await LoginPreferences.enabled();
    final email = await LoginPreferences.email();
    if (!mounted) return;
    setState(() {
      _rememberEmail = enabled;
      if (_emailController.text.isEmpty && email != null) {
        _emailController.text = email;
      }
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  void setAuthError(String? message) => setState(() => _error = message);

  Future<void> _forgotPassword() async {
    final prefill = _emailController.text.trim();
    final submitted = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(initialEmail: prefill),
    );
    if (submitted == null || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    await runAuthAction(
      () async {
        await AuthRepository.instance.forgotPassword(email: submitted);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Se esse e-mail estiver cadastrado, você receberá um código em instantes.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
          context.push(ResetPasswordPage.routeName, extra: submitted);
        }
      },
      onDone: () => setState(() => _loading = false),
      genericError: 'Erro ao enviar e-mail. Tente novamente.',
    );
  }

  Future<void> _submit() async {
    // Protege também o envio pelo teclado: dois callbacks no mesmo frame não
    // podem transformar um único toque percebido pelo usuário em duas chamadas.
    if (_loading) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Preencha e-mail e senha.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    await runAuthAction(() async {
      await AuthRepository.instance.login(email: email, password: password);
      await LoginPreferences.setEnabled(_rememberEmail, email: email);
      TextInput.finishAutofillContext(shouldSave: _rememberEmail);
      await LauncherProfileStore.instance.beginAuthenticatedSession(email);
      // Força reload do perfil — sem isso, logar com outra conta na mesma
      // sessão do app mostra o perfil da conta anterior (userSettingsProvider
      // fica em cache pro processo inteiro).
      ref.invalidate(userSettingsProvider);
      AppRouter.authNotifier.setAuthenticated(true);
      if (mounted) await navigateAfterAuth(context);
    }, onDone: () => setState(() => _loading = false));
  }

  Future<void> _loginWithGoogle() async {
    if (!ApiConfig.googleBrowserLogin) {
      return _socialLogin('google', SocialSignIn.instance.signInWithGoogle);
    }
    if (_loading) return;
    await context.push<void>(GoogleBrowserLoginPage.routeName);
  }

  Future<void> _loginWithApple() =>
      _socialLogin('apple', SocialSignIn.instance.signInWithApple);

  Future<void> _socialLogin(
    String provider,
    Future<String> Function() nativeSignIn,
  ) async {
    if (_loading) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final String idToken;
    try {
      idToken = await nativeSignIn();
    } on SocialSignInCancelled {
      setState(() => _loading = false);
      return;
    } catch (_) {
      final label = provider == 'google' ? 'Google' : 'Apple';
      setState(() {
        _loading = false;
        _error = 'Não foi possível continuar com $label. Tente novamente.';
      });
      return;
    }

    await runAuthAction(() async {
      final email = provider == 'google'
          ? await AuthRepository.instance.loginWithGoogle(idToken: idToken)
          : await AuthRepository.instance.loginWithApple(idToken: idToken);
      await LauncherProfileStore.instance.beginAuthenticatedSession(email);
      ref.invalidate(userSettingsProvider);
      AppRouter.authNotifier.setAuthenticated(true);
      if (mounted) await navigateAfterAuth(context);
    }, onDone: () => setState(() => _loading = false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Entrar',
          style: theme.textTheme.headlineMedium?.copyWith(fontSize: 24),
        ),
        const SizedBox(height: 4),
        Text(
          'Entre para acessar sua central de streaming.',
          style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
        ),
        const SizedBox(height: 16),
        AuthTextField(
          controller: _emailController,
          label: 'E-mail',
          autofillHints: _rememberEmail
              ? const [AutofillHints.username, AutofillHints.email]
              : null,
          keyboardType: TextInputType.emailAddress,
          enabled: !_loading,
        ),
        const SizedBox(height: 10),
        AuthTextField(
          controller: _passwordController,
          label: 'Senha',
          autofillHints: _rememberEmail ? const [AutofillHints.password] : null,
          obscureText: _obscurePassword,
          onToggleObscure: () =>
              setState(() => _obscurePassword = !_obscurePassword),
          enabled: !_loading,
          onSubmitted: (_) => _submit(),
        ),
        CheckboxListTile(
          key: const ValueKey('login-remember-email'),
          value: _rememberEmail,
          onChanged: _loading
              ? null
              : (value) async {
                  final enabled = value ?? false;
                  setState(() => _rememberEmail = enabled);
                  await LoginPreferences.setEnabled(enabled);
                },
          title: const Text('Lembrar e-mail', style: TextStyle(fontSize: 13)),
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _loading ? null : _forgotPassword,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Esqueci minha senha'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 4),
          AuthErrorBanner(message: _error!),
        ],
        const SizedBox(height: 4),
        AuthSubmitButton(
          label: 'Entrar',
          loading: _loading,
          onPressed: _submit,
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF14171A),
          borderRadius: 10,
          height: 46,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Divider(color: Colors.white.withValues(alpha: 0.08)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'ou continue com',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
              ),
            ),
            Expanded(
              child: Divider(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AuthSocialButton(
                label: 'Google',
                iconAsset: 'assets/icons/google_logo.png',
                onPressed: _loading ? null : _loginWithGoogle,
              ),
            ),
            // Sign in with Apple só é oferecido no iOS nesta rodada — no
            // Android exigiria Services ID + web-redirect (infra bem mais
            // pesada, fora de escopo). Ver .specs/login-social-google-apple.md.
            if (Platform.isIOS) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AuthSocialButton(
                  label: 'Apple',
                  icon: Icons.apple_rounded,
                  onPressed: _loading ? null : _loginWithApple,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 0,
          children: [
            Text(
              'Não tem conta?',
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
            ),
            TextButton(
              onPressed: _loading
                  ? null
                  : () => context.push(RegisterPage.routeName),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Criar conta'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Dialog(
      backgroundColor: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recuperar senha',
              style: theme.textTheme.headlineMedium?.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 6),
            Text(
              'Informe seu e-mail e enviaremos um código de recuperação.',
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 16),
            AuthTextField(
              controller: _ctrl,
              label: 'E-mail',
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 20),
            AuthSubmitButton(
              label: 'Enviar',
              loading: false,
              onPressed: _submit,
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF14171A),
              borderRadius: 10,
              height: 46,
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Cancelar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    final email = _ctrl.text.trim();
    if (email.isEmpty) return;
    Navigator.of(context).pop(email);
  }
}
