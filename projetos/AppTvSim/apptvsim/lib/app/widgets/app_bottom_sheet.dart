import 'package:flutter/material.dart';

/// Mostra um bottom sheet com o "chrome" padrão do app: cantos arredondados
/// e fundo escuro, com altura livre (rolável) — usado pelas telas de
/// Programação (Ao Vivo) e Episódios baixados (Minha Lista).
Future<T?> showAppBottomSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF16181C),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: builder,
  );
}

/// Miolo do bottom sheet acima: alça de arraste, cabeçalho fixo e corpo
/// rolável, limitado a 85% da altura da tela.
class AppBottomSheetShell extends StatelessWidget {
  const AppBottomSheetShell({
    super.key,
    required this.header,
    required this.body,
  });

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              header,
              const SizedBox(height: 20),
              Flexible(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
