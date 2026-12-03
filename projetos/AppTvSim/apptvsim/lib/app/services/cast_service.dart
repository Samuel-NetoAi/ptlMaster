import 'dart:io';

import 'package:flutter_chrome_cast/cast_context.dart';
import 'package:flutter_chrome_cast/discovery.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_chrome_cast/enums.dart';
import 'package:flutter_chrome_cast/media.dart';
import 'package:flutter_chrome_cast/models.dart';
import 'package:flutter_chrome_cast/session.dart';

/// Centraliza a integração com o Google Cast SDK (`flutter_chrome_cast`).
///
/// Usa o Default Media Receiver do Google
/// (`GoogleCastDiscoveryCriteria.kDefaultApplicationId`) — sem receiver
/// customizado hospedado. Validado que o servidor de vídeo
/// (`player.tvsimbrasil.com.br`) não exige nenhum header HTTP especial para
/// servir a URL HLS assinada, então o Default Media Receiver consegue
/// reproduzi-la diretamente, sem precisar de `customData`/receiver próprio.
abstract final class CastService {
  // Temporariamente indisponível nesta distribuição. Reativar com as
  // declarações Android e demonstração real exigidas pelo Google Play.
  static const enabled = false;

  static Future<void> initialize() async {
    if (!enabled) return;
    const appId = GoogleCastDiscoveryCriteria.kDefaultApplicationId;

    final options = Platform.isIOS
        ? IOSGoogleCastOptions(
            GoogleCastDiscoveryCriteriaInitialize.initWithApplicationID(appId),
          )
        : GoogleCastOptionsAndroid(appId: appId);

    await GoogleCastContext.instance.setSharedInstanceWithOptions(options);
  }

  static Stream<List<GoogleCastDevice>> get devicesStream =>
      GoogleCastDiscoveryManager.instance.devicesStream;

  static Stream<GoogleCastSession?> get sessionStream => enabled
      ? GoogleCastSessionManager.instance.currentSessionStream
      : const Stream<GoogleCastSession?>.empty();

  static Stream<GoggleCastMediaStatus?> get mediaStatusStream =>
      GoogleCastRemoteMediaClient.instance.mediaStatusStream;

  static bool get isConnected =>
      GoogleCastSessionManager.instance.connectionState ==
      GoogleCastConnectState.connected;

  static String? get connectedDeviceName =>
      GoogleCastSessionManager.instance.currentSession?.device?.friendlyName;

  static Duration get playerPosition =>
      GoogleCastRemoteMediaClient.instance.playerPosition;

  static void startDiscovery() =>
      GoogleCastDiscoveryManager.instance.startDiscovery();

  static void stopDiscovery() =>
      GoogleCastDiscoveryManager.instance.stopDiscovery();

  static Future<bool> connect(GoogleCastDevice device) =>
      GoogleCastSessionManager.instance.startSessionWithDevice(device);

  static Future<bool> disconnect() =>
      GoogleCastSessionManager.instance.endSessionAndStopCasting();

  /// Carrega a fonte HLS atual no dispositivo conectado, retomando a partir
  /// de [startPosition] (handoff da posição local para a TV).
  static Future<void> loadMedia({
    required String contentId,
    required Uri streamUrl,
    required String title,
    String? subtitle,
    Duration? duration,
    Duration startPosition = Duration.zero,
    bool autoPlay = true,
  }) {
    return GoogleCastRemoteMediaClient.instance.loadMedia(
      GoogleCastMediaInformation(
        contentId: contentId,
        streamType: CastMediaStreamType.buffered,
        contentType: 'application/vnd.apple.mpegurl',
        contentUrl: streamUrl,
        duration: duration,
        metadata: GoogleCastMovieMediaMetadata(
          title: title,
          subtitle: subtitle,
        ),
      ),
      autoPlay: autoPlay,
      playPosition: startPosition,
    );
  }

  static Future<void> play() => GoogleCastRemoteMediaClient.instance.play();

  static Future<void> pause() => GoogleCastRemoteMediaClient.instance.pause();

  static Future<void> seekTo(Duration position) => GoogleCastRemoteMediaClient
      .instance
      .seek(GoogleCastMediaSeekOption(position: position));
}
