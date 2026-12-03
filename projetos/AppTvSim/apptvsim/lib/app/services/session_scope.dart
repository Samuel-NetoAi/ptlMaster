import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../router/app_router.dart';
import 'session_service.dart';

/// Invalida dados pessoais também quando a saída não foi iniciada pela tela.
final sessionScopeProvider = Provider<Object>((ref) {
  void changed() => ref.invalidateSelf();
  SessionService.instance.addListener(changed);
  AppRouter.authNotifier.addListener(changed);
  ref.onDispose(() {
    SessionService.instance.removeListener(changed);
    AppRouter.authNotifier.removeListener(changed);
  });
  return Object();
});
