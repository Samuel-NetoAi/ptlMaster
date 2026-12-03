import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Encapsula o `speech_to_text` pra busca por voz — compartilhado por toda
/// tela que tiver uma barra de busca (Início hoje; Explorar quando ganhar a
/// própria, ver busca contextual), pra não reinicializar o plugin (e o
/// diálogo de permissão do sistema) a cada tela nova.
class VoiceSearchController {
  VoiceSearchController._();
  static final instance = VoiceSearchController._();

  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  void Function()? _onDone;

  bool get isListening => _speech.isListening;

  Future<bool> _ensureInitialized() async {
    if (_initialized) return _speech.isAvailable;
    _initialized = true;
    try {
      return await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _onDone?.call();
          }
        },
      );
    } on Object {
      // Sem canal de plataforma (ex.: rodando em teste) ou plugin
      // indisponível no aparelho — trata como "sem reconhecimento de voz
      // disponível" em vez de derrubar quem chamou.
      return false;
    }
  }

  /// Começa a ouvir. [onResult] é chamado a cada trecho reconhecido —
  /// parcial (enquanto a pessoa ainda fala) e final — quem chama decide o
  /// que fazer com `isFinal` (ex.: só disparar a busca de fato quando for
  /// true). [onDone] avisa quando a escuta terminou (silêncio, erro ou
  /// `stop()`), pra quem chama voltar a UI ao estado normal.
  ///
  /// Retorna `false` sem começar a ouvir se o dispositivo não tiver
  /// reconhecimento de voz disponível ou a permissão de microfone for
  /// negada — quem chama decide como avisar o usuário (ex.: snackbar).
  Future<bool> start({
    required void Function(String text, bool isFinal) onResult,
    void Function()? onDone,
  }) async {
    final available = await _ensureInitialized();
    if (!available) return false;

    _onDone = onDone;
    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          onResult(result.recognizedWords, result.finalResult);
        },
      );
    } on Object {
      return false;
    }
    return true;
  }

  Future<void> stop() => _speech.stop();

  Future<void> cancel() => _speech.cancel();
}
