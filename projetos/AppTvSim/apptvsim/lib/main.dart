import 'dart:async';

import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/services/failure_diagnostics.dart';
import 'app/startup_gate.dart';
import 'app/services/startup_runner.dart';
import 'app/network/api_client.dart';
import 'app/services/app_orientation_service.dart';
import 'app/services/cast_service.dart';
import 'app/services/deep_link_service.dart';
import 'app/services/dev_session.dart';
import 'app/services/personal_data_storage.dart';
import 'app/services/progress_sync_service.dart';
import 'app/services/downloads_storage.dart';
import 'app/services/offline/offline_downloads.dart';
import 'app/services/watchlist_storage.dart';
import 'features/canais/data/canal_store.dart';
import 'features/shorts/data/short_favorites_repository.dart';
import 'features/player/data/player_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installFailureDiagnostics();
  unawaited(FailureDiagnostics.instance.initialize());
  runApp(
    StartupGate(
      initialize: initializeApp,
      appBuilder: () => const AppTvSimApp(),
    ),
  );
}

final _progressSync = ProgressSyncService(
  synchronize: () async {
    await Future.wait([
      PlayerRepository.instance.syncPendingProgress(),
      ShortFavoritesRepository.instance.sync(),
    ]);
  },
);

Future<void> initializeApp() async {
  const startup = StartupRunner();
  await startup.requiredStep(StartupStage.api, ApiClient.init);
  await startup.requiredStep(
    StartupStage.personalData,
    PersonalDataStorage.instance.initializeLegacyOwner,
  );
  // Restrita a debug + API local; preserva as guardas existentes.
  await startup.requiredStep(
    StartupStage.devSession,
    DevSession.applyIfConfigured,
  );
  await startup.requiredStep(StartupStage.channel, CanalStore.instance.load);
  await startup.requiredStep(StartupStage.migrations, () async {
    await Future.wait([
      WatchlistStorage.instance.migrateLegacyDataIfNeeded(),
      DownloadsStorage.instance.migrateLegacyDataIfNeeded(),
    ]);
  });
  await startup.optionalStep(
    StartupStage.orientation,
    AppOrientationService.lockPortrait,
  );
  // Resolver o link antes do splash quando possível; plugins opcionais têm
  // prazo limitado e suas exceções não bloqueiam o app.
  await startup.optionalStep(StartupStage.links, DeepLinkService.init);
  unawaited(startup.optionalStep(StartupStage.cast, CastService.initialize));
  await startup.optionalStep(StartupStage.progressSync, _progressSync.start);
  // Retoma downloads interrompidos; nunca bloqueia a abertura.
  unawaited(
    startup.optionalStep(
      StartupStage.offlineDownloads,
      OfflineDownloads.instance.initialize,
    ),
  );
}
