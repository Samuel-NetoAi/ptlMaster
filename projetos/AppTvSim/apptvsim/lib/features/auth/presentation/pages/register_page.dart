import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/network/api_config.dart';
import '../../../../app/router/app_router.dart';
import '../../../../app/services/post_auth_navigation.dart';
import '../../../account/presentation/providers/user_settings_providers.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/data/launcher_profile_store.dart';
import '../../../auth/data/password_strength.dart';
import '../../../auth/data/social_sign_in.dart';
import '../auth_action_runner.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/auth_social_button.dart';
import '../widgets/auth_submit_button.dart';
import '../widgets/auth_text_field.dart';
import 'login_page.dart';
import 'google_browser_login_page.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  static const routeName = '/register';

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with AuthActionRunner<RegisterPage> {
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _loading = false;
  String? _error;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  void setAuthError(String? message) => setState(() => _error = message);

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmation = _confirmPasswordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Preencha todos os campos.');
      return;
    }
    if (password != confirmation) {
      setState(() => _error = 'As senhas não coincidem.');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'A senha deve ter no mínimo 8 caracteres.');
      return;
    }
    if (!isStrongPassword(password)) {
      setState(
        () => _error =
            'A senha deve ter letra maiúscula, minúscula, número e símbolo.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    await runAuthAction(() async {
      await AuthRepository.instance.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: confirmation,
      );
      await LauncherProfileStore.instance.beginAuthenticatedSession(email);
      // O nome já foi digitado no formulário de cadastro — usa ele direto
      // no launcher em vez de perguntar de novo na tela de primeiro acesso.
      await LauncherProfileStore.instance.saveDisplayName(
        name,
        authenticated: true,
      );
      // Ver login_page.dart — mesmo motivo: userSettingsProvider fica em
      // cache pro processo inteiro do app, precisa invalidar ao trocar de
      // conta na mesma sessão.
      if (mounted) {
        ProviderScope.containerOf(
          context,
          listen: false,
        ).invalidate(userSettingsProvider);
      }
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
      if (mounted) {
        ProviderScope.containerOf(
          context,
          listen: false,
        ).invalidate(userSettingsProvider);
      }
      AppRouter.authNotifier.setAuthenticated(true);
      if (mounted) await navigateAfterAuth(context);
    }, onDone: () => setState(() => _loading = false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Sem colagem de fundo aqui (diferente de Welcome/Login) — formulário
    // de 4 campos já preenche a tela sozinho, e o hero só forçava rolagem
    // sem necessidade. Ver AuthHeroScaffold pras outras telas de entrada.
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _loading
                        ? null
                        : () => context.canPop()
                              ? context.pop()
                              : context.go(LoginPage.routeName),
                    tooltip: 'Voltar',
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Criar conta',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 24,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Preencha os dados abaixo para continuar o cadastro.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        AuthTextField(
                          controller: _nameController,
                          label: 'Nome',
                          enabled: !_loading,
                        ),
                        const SizedBox(height: 10),
                        AuthTextField(
                          controller: _emailController,
                          label: 'E-mail',
                          keyboardType: TextInputType.emailAddress,
                          enabled: !_loading,
                        ),
                        const SizedBox(height: 10),
                        AuthTextField(
                          controller: _passwordController,
                          label: 'Senha',
                          helperText:
                              '8+ caracteres, com maiúscula, minúscula, número e símbolo.',
                          obscureText: _obscurePassword,
                          onToggleObscure: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          enabled: !_loading,
                        ),
                        const SizedBox(height: 4),
                        AuthTextField(
                          controller: _confirmPasswordController,
                          label: 'Confirmar senha',
                          obscureText: _obscureConfirmPassword,
                          onToggleObscure: () => setState(
                            () => _obscureConfirmPassword =
                                !_obscureConfirmPassword,
                          ),
                          enabled: !_loading,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 4),
                          AuthErrorBanner(message: _error!),
                        ],
                        const SizedBox(height: 20),
                        AuthSubmitButton(
                          label: 'Criar conta',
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
                              child: Divider(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                'ou continue com',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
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
                            // Sign in with Apple só é oferecido no iOS nesta
                            // rodada — ver login_page.dart / .specs/login-
                            // social-google-apple.md.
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
                              'Já tem conta?',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                              ),
                            ),
                            TextButton(
                              onPressed: _loading
                                  ? null
                                  : () => context.canPop()
                                        ? context.pop()
                                        : context.go(LoginPage.routeName),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Entrar'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
