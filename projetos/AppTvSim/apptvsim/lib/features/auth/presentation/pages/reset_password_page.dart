import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/auth_repository.dart';
import '../../data/password_strength.dart';
import '../auth_action_runner.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/auth_hero_back_button.dart';
import '../widgets/auth_hero_scaffold.dart';
import '../widgets/auth_submit_button.dart';
import '../widgets/auth_text_field.dart';
import 'login_page.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, required this.email});

  static const routeName = '/reset-password';

  final String email;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage>
    with AuthActionRunner<ResetPasswordPage> {
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _loading = false;
  bool _resending = false;
  String? _error;

  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  void setAuthError(String? message) => setState(() => _error = message);

  Future<void> _resendCode() async {
    setState(() => _resending = true);
    await runAuthAction(
      () async {
        await AuthRepository.instance.forgotPassword(email: widget.email);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Código reenviado. Confira seu e-mail.'),
            ),
          );
        }
      },
      onDone: () => setState(() => _resending = false),
      genericError: 'Erro ao reenviar código. Tente novamente.',
    );
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    final password = _passwordController.text;
    final confirmation = _confirmPasswordController.text;

    if (code.length != 6) {
      setState(
        () => _error = 'Informe o código de 6 dígitos recebido por e-mail.',
      );
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = 'Informe a nova senha.');
      return;
    }
    if (password != confirmation) {
      setState(() => _error = 'As senhas não coincidem.');
      return;
    }
    if (password.length < 8 || !isStrongPassword(password)) {
      setState(
        () => _error =
            'A senha deve ter 8+ caracteres, com maiúscula, minúscula, número e símbolo.',
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    await runAuthAction(() async {
      await AuthRepository.instance.resetPassword(
        email: widget.email,
        code: code,
        password: password,
        passwordConfirmation: confirmation,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Senha redefinida com sucesso. Faça login.'),
          ),
        );
        context.go(LoginPage.routeName);
      }
    }, onDone: () => setState(() => _loading = false));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AuthHeroScaffold(
      heroLeading: AuthHeroBackButton(enabled: !_loading),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Redefinir senha',
            style: theme.textTheme.headlineMedium?.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 4),
          Text(
            'Enviamos um código de 6 dígitos para ${widget.email}. '
            'Informe-o abaixo junto com sua nova senha.',
            style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 16),
          AuthTextField(
            controller: _codeController,
            label: 'Código',
            keyboardType: TextInputType.number,
            enabled: !_loading,
          ),
          const SizedBox(height: 10),
          AuthTextField(
            controller: _passwordController,
            label: 'Nova senha',
            helperText:
                '8+ caracteres, com maiúscula, minúscula, número e símbolo.',
            obscureText: _obscurePassword,
            onToggleObscure: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            enabled: !_loading,
          ),
          const SizedBox(height: 4),
          AuthTextField(
            controller: _confirmPasswordController,
            label: 'Confirmar nova senha',
            obscureText: _obscureConfirmPassword,
            onToggleObscure: () => setState(
              () => _obscureConfirmPassword = !_obscureConfirmPassword,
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
            label: 'Redefinir senha',
            loading: _loading,
            onPressed: _submit,
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF14171A),
            borderRadius: 10,
            height: 46,
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: (_loading || _resending) ? null : _resendCode,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(_resending ? 'Reenviando...' : 'Reenviar código'),
            ),
          ),
        ],
      ),
    );
  }
}
