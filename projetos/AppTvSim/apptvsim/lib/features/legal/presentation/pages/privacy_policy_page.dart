import 'package:flutter/material.dart';

import '../widgets/legal_document_placeholder.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  static const routeName = '/politica-de-privacidade';

  @override
  Widget build(BuildContext context) {
    return const LegalDocumentPlaceholder(title: 'Política de Privacidade');
  }
}
