package com.tvsimbrasil.simplay

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // FlutterActivityAndFragmentDelegate.onNewIntent (chamado pelo
    // onNewIntent padrão do FlutterActivity) ignora
    // flutter_deeplinking_enabled=false e sempre encaminha a Intent inteira
    // como rota pro GoRouter via pushRouteInformation — como os App Links de
    // short usam a URL completa (https://...), o GoRouter não casa nenhuma
    // rota e mostra "Page Not Found" por cima de qualquer navegação real que
    // o app_links/DeepLinkService (que já trata o link certo, por fora do
    // GoRouter) tenha acabado de fazer.
    //
    // Reimplementa só a parte que os plugins (app_links incluso) realmente
    // precisam — encaminhar a Intent pra superfície de controle da engine —
    // sem repassar pro canal de navegação.
    override fun onNewIntent(intent: Intent) {
        setIntent(intent)
        flutterEngine?.activityControlSurface?.onNewIntent(intent)
    }
}
