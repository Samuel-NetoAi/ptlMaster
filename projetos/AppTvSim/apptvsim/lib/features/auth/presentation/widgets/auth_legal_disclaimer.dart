import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../legal/presentation/pages/privacy_policy_page.dart';
import '../../../legal/presentation/pages/terms_of_use_page.dart';

/// Aviso legal exigido pelas lojas de app — precisa ficar visível antes do
/// login/cadastro, mesmo enquanto os documentos ainda são placeholders.
class AuthLegalDisclaimer extends StatefulWidget {
  const AuthLegalDisclaimer({super.key, this.enabled = true});

  final bool enabled;

  @override
  State<AuthLegalDisclaimer> createState() => _AuthLegalDisclaimerState();
}

class _AuthLegalDisclaimerState extends State<AuthLegalDisclaimer> {
  final _termsRecognizer = TapGestureRecognizer();
  final _privacyRecognizer = TapGestureRecognizer();

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _termsRecognizer.onTap = widget.enabled
        ? () => context.push(TermsOfUsePage.routeName)
        : null;
    _privacyRecognizer.onTap = widget.enabled
        ? () => context.push(PrivacyPolicyPage.routeName)
        : null;

    final baseStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.5),
      fontSize: 11.5,
      height: 1.4,
    );
    final linkStyle = baseStyle.copyWith(
      color: Colors.white.withValues(alpha: 0.85),
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
      decorationColor: Colors.white.withValues(alpha: 0.4),
    );

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          const TextSpan(text: 'Ao continuar, você concorda com nossos '),
          TextSpan(
            text: 'Termos de Uso',
            style: linkStyle,
            recognizer: _termsRecognizer,
          ),
          const TextSpan(text: ' e nossa '),
          TextSpan(
            text: 'Política de Privacidade',
            style: linkStyle,
            recognizer: _privacyRecognizer,
          ),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
