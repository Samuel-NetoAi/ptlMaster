import 'package:flutter/material.dart';

import '../../../../app/widgets/app_bottom_sheet.dart';
import '../../data/models/short_video.dart';

enum ShortSafetyAction { interested, notInterested, report }

/// O que a pessoa não quer (códigos iguais aos da API): o conteúdo
/// (`topic`), o programa, ou não disse (`video`, sinal fraco). Assunto e
/// programa são só rebaixados no feed, nunca removidos.
enum NotInterestedReason {
  video('video'),
  topic('topic'),
  program('program');

  const NotInterestedReason(this.code);

  final String code;
}

/// Motivos de denúncia de um Short (códigos iguais aos da API).
enum ShortReportReason {
  spam('spam', 'Spam ou golpe'),
  offensive('offensive', 'Ofensivo ou discurso de ódio'),
  misleading('misleading', 'Informação enganosa'),
  inappropriate('inappropriate', 'Conteúdo impróprio ou sexual'),
  other('other', 'Outro motivo');

  const ShortReportReason(this.code, this.label);

  final String code;
  final String label;
}

const _danger = Color(0xFFFF4D5E);

/// Botão de segurança do Explorar: interesse e denúncia.
Future<ShortSafetyAction?> showShortSafetySheet(BuildContext context) {
  return showAppBottomSheet<ShortSafetyAction>(
    context,
    (sheetContext) => AppBottomSheetShell(
      key: const ValueKey('short-safety-sheet'),
      header: const SizedBox.shrink(),
      body: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SafetyOption(
              key: const ValueKey('short-safety-interested'),
              icon: Icons.thumb_up_alt_outlined,
              label: 'Tenho interesse',
              onTap: () =>
                  Navigator.of(sheetContext).pop(ShortSafetyAction.interested),
            ),
            _SafetyOption(
              key: const ValueKey('short-safety-not-interested'),
              icon: Icons.not_interested_rounded,
              label: 'Não tenho interesse',
              onTap: () => Navigator.of(
                sheetContext,
              ).pop(ShortSafetyAction.notInterested),
            ),
            _SafetyOption(
              key: const ValueKey('short-safety-report'),
              icon: Icons.flag_outlined,
              label: 'Denunciar anúncio',
              color: _danger,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ShortSafetyAction.report),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Depois de "Não tenho interesse": pergunta rápida do porquê. Só mostra
/// as opções que fazem sentido para o vídeo (assunto exige hashtags,
/// programa exige vínculo). Fechar sem escolher conta como "só este vídeo".
/// Aviso depois do "Não tenho interesse", conforme o que foi escolhido.
String notInterestedMessage(
  NotInterestedReason reason,
  ShortVideo short,
) => switch (reason) {
  NotInterestedReason.program =>
    'Vamos mostrar menos de ${short.relatedContent?.title ?? 'este programa'}.',
  _ => 'Vamos mostrar menos conteúdos como este.',
};

typedef NotInterestedChoice = ({NotInterestedReason reason, String? note});

/// Depois de "Não tenho interesse": é o programa ou o conteúdo? No
/// conteúdo, a pessoa pode (se quiser) escrever o que não curtiu. Fechar
/// sem escolher vira um sinal fraco (`video`), que só pesa com repetição.
Future<NotInterestedChoice> showNotInterestedSheet(
  BuildContext context,
  ShortVideo short,
) async {
  final program = short.relatedContent?.title.trim();
  final reason = await showAppBottomSheet<NotInterestedReason>(
    context,
    (sheetContext) => AppBottomSheetShell(
      key: const ValueKey('short-not-interested-reasons'),
      header: const Text(
        'O que você não quer ver?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (program != null && program.isNotEmpty)
              _SafetyOption(
                key: const ValueKey('short-not-interested-program'),
                icon: Icons.tv_off_outlined,
                label: 'Não quero este programa',
                detail: 'Ver menos de $program',
                onTap: () =>
                    Navigator.of(sheetContext).pop(NotInterestedReason.program),
              ),
            _SafetyOption(
              key: const ValueKey('short-not-interested-content'),
              icon: Icons.block_rounded,
              label: 'Não quero este conteúdo',
              detail: 'O assunto deste vídeo',
              onTap: () =>
                  Navigator.of(sheetContext).pop(NotInterestedReason.topic),
            ),
          ],
        ),
      ),
    ),
  );
  if (reason == null) return (reason: NotInterestedReason.video, note: null);
  if (reason != NotInterestedReason.topic || !context.mounted) {
    return (reason: reason, note: null);
  }
  final note = await showAppBottomSheet<String>(
    context,
    (_) => const _ContentNoteSheet(),
  );
  final trimmed = note?.trim();
  return (
    reason: reason,
    note: trimmed == null || trimmed.isEmpty ? null : trimmed,
  );
}

/// Texto opcional: o que a pessoa não curtiu no conteúdo.
class _ContentNoteSheet extends StatefulWidget {
  const _ContentNoteSheet();

  @override
  State<_ContentNoteSheet> createState() => _ContentNoteSheetState();
}

class _ContentNoteSheetState extends State<_ContentNoteSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Sobe com o teclado.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AppBottomSheetShell(
        key: const ValueKey('short-not-interested-note'),
        header: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Seu feedback',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Conte o que não te agradou neste conteúdo. '
              'Isso nos ajuda a entender melhor o problema.',
              style: TextStyle(
                color: Color(0x99FFFFFF),
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('short-not-interested-note-field'),
                controller: _controller,
                autofocus: true,
                cursorColor: Colors.white,
                maxLength: 280,
                maxLines: 3,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Escreva aqui (opcional)',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 14,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF24272B),
                  counterStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                  // Branco fino no foco (o tema usaria a cor do canal).
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.7),
                      width: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('short-not-interested-note-skip'),
                      onPressed: () => Navigator.of(context).pop(''),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Pular'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('short-not-interested-note-send'),
                      onPressed: () =>
                          Navigator.of(context).pop(_controller.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        minimumSize: const Size.fromHeight(40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text('Enviar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segunda etapa da denúncia: o motivo.
Future<ShortReportReason?> showShortReportReasonSheet(BuildContext context) {
  return showAppBottomSheet<ShortReportReason>(
    context,
    (sheetContext) => AppBottomSheetShell(
      key: const ValueKey('short-report-reasons'),
      header: const Text(
        'Por que você está denunciando?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final reason in ShortReportReason.values)
              _SafetyOption(
                key: ValueKey('short-report-reason-${reason.code}'),
                label: reason.label,
                onTap: () => Navigator.of(sheetContext).pop(reason),
              ),
          ],
        ),
      ),
    ),
  );
}

class _SafetyOption extends StatelessWidget {
  const _SafetyOption({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.detail,
    this.color = Colors.white,
  });

  final IconData? icon;
  final String label;
  final String? detail;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
