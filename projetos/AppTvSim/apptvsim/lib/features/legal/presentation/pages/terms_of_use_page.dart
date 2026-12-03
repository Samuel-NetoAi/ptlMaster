import 'package:flutter/material.dart';

import '../widgets/legal_document_placeholder.dart';

class TermsOfUsePage extends StatelessWidget {
  const TermsOfUsePage({super.key});

  static const routeName = '/termos-de-uso';

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentPlaceholder(title: 'Termos de Uso');
  }
}
