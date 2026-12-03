import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'network/api_config.dart';
import 'services/account_switcher.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';
import 'theme/channel_theme_resolver.dart';
import '../features/canais/data/canal_store.dart';

class AppTvSimApp extends StatelessWidget {
  const AppTvSimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      // Riverpod 3 liga retry automático por padrão; os repositórios deste
      // app já tratam falha de rede sozinhos (retornam vazio/null e logam),
      // então um retry por cima seria redundante e esconderia falha real de
      // backend atrás de tentativas silenciosas. Desligado pra manter o
      // comportamento atual, previsível.
      retry: (retryCount, error) => null,
      child: AnimatedBuilder(
        animation: CanalStore.instance,
        builder: (context, _) {
          final appearance = ChannelThemeResolver.resolve(
            CanalStore.instance.current,
          );
          return MaterialApp.router(
            title: 'TV Sim Brasil',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark(appearance: appearance),
            scrollBehavior: const MaterialScrollBehavior().copyWith(
              overscroll: false,
            ),
            routerConfig: AppRouter.router,
            // Faixa fixa quando o app aponta pra uma API que não é a de
            // produção — evita confundir "API local sem Google" com bug de
            // login (incidente de 2026-11-12).
            builder: (context, child) {
              final content = _AccountSwitchOverlay(
                child: child ?? const SizedBox.shrink(),
              );
              return ApiConfig.isNonProductionApi
                  ? Banner(
                      message: 'API LOCAL',
                      location: BannerLocation.topEnd,
                      color: const Color(0xFFE53935),
                      child: content,
                    )
                  : content;
            },
          );
        },
      ),
    );
  }
}

/// Cobre o app enquanto a conta é trocada: a navegação passa pelo login
/// por um instante e não deve aparecer.
class _AccountSwitchOverlay extends StatelessWidget {
  const _AccountSwitchOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: AccountSwitcher.busy,
      child: child,
      builder: (context, message, child) => Stack(
        children: [
          child!,
          if (message != null)
            Positioned.fill(
              child: ColoredBox(
                key: const ValueKey('account-switch-overlay'),
                color: Colors.black,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Colors.white),
                      const SizedBox(height: 18),
                      Text(
                        message,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          decoration: TextDecoration.none,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
