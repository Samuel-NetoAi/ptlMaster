import 'package:flutter/services.dart';

/// Centraliza a política de orientação do app.
///
/// A interface permanece em retrato. A única exceção atual é a reprodução de
/// conteúdo em `PlayerPage`, que libera o sensor enquanto a rota está aberta.
abstract final class AppOrientationService {
  static const portraitOnly = <DeviceOrientation>[DeviceOrientation.portraitUp];

  static const fullscreenLandscape = <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  static const videoPlayback = <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  static Future<void> lockPortrait() =>
      SystemChrome.setPreferredOrientations(portraitOnly);

  static Future<void> enableVideoRotation() =>
      SystemChrome.setPreferredOrientations(videoPlayback);
}
