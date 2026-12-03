class ApiConfig {
  ApiConfig._();

  // Default aponta para a API de produção, não para backend local — assim
  // quem der pull roda contra dado real sem precisar subir o Laravel local.
  //
  // NÃO edite este valor pro IP/porta da sua máquina — isso aponta todo
  // mundo que der pull depois de você pra sua rede local. Para testar
  // contra backend local (emulador Android: 10.0.2.2; device físico: IP da
  // sua máquina), sobrescreva via --dart-define=API_BASE_URL=... no seu
  // .vscode/launch.json local (gitignored, não versiona).
  static const _baseUrlDev = _baseUrlProd;
  static const _baseUrlProd = 'https://api-streaming.tvsimbrasil.com.br/api';
  static const _baseUrlOverride = String.fromEnvironment('API_BASE_URL');

  // For APK distribution, prefer --dart-define=API_BASE_URL=... so the app
  // points to a backend that is actually reachable by the device.
  static const activeBaseUrl = _baseUrlOverride != ''
      ? _baseUrlOverride
      : bool.fromEnvironment('dart.vm.product')
      ? _baseUrlProd
      : _baseUrlDev;

  /// true quando o app NÃO está falando com a API de produção (ex.: rodado
  /// com --dart-define=API_BASE_URL apontando pra API local). Nesse modo o
  /// login Google não funciona — a API local não tem as credenciais OAuth.
  /// Usado pelo aviso visível em app.dart para o desvio não passar batido.
  static const isNonProductionApi = activeBaseUrl != _baseUrlProd;

  static const connectTimeoutMs = 10000;
  // O dev server usa AWS RDS com ~2s/query e fila single-thread; em dev o
  // timeout generoso evita falso "fora de conexão" enquanto a Home carrega.
  static const receiveTimeoutMs = bool.fromEnvironment('dart.vm.product')
      ? 15000
      : 60000;

  static const videoRequestHeaders = {'Referer': 'https://tvsimbrasil.com.br/'};

  // Login social — Google. Não são segredos (o app embarca esses IDs no
  // binário de qualquer forma, igual GoogleService-Info.plist/google-
  // services.json em qualquer app com Google Sign-In) — por isso ficam direto
  // no código, mesmo padrão de shortsPublicHost acima. Ver
  // .specs/login-social-google-apple.md.
  //
  // Web Client ID: usado como serverClientId — garante que o id_token sempre
  // chega com essa audience, independente da plataforma; é o único que o
  // backend valida (bate com GOOGLE_OAUTH_CLIENT_ID no .env).
  static const googleServerClientId =
      '45412172994-iuo2lmklptcltpufaof4inme27kth1r9.apps.googleusercontent.com';

  // Client ID iOS — só usado na inicialização nativa do SDK no iOS (Android
  // resolve tudo via serverClientId, não precisa do client id da própria
  // plataforma).
  static const googleIosClientId =
      '45412172994-ebqsbtf6lns09oqg6hjbhgr74j2j1935.apps.googleusercontent.com';

  // Usa por padrão o fluxo pelo navegador, validado no aparelho real.
  // Mantém emulador e release no mesmo fluxo, sem depender do cadastro
  // OAuth da assinatura Android de debug. Para testar o SDK nativo,
  // sobrescrever com --dart-define=GOOGLE_BROWSER_LOGIN=false.
  static const googleBrowserLogin = bool.fromEnvironment(
    'GOOGLE_BROWSER_LOGIN',
    defaultValue: true,
  );

  /// Resolve imagens publicadas pelo Laravel contra o mesmo host da API.
  /// Uploads podem ser persistidos como `/storage/...` ou com APP_URL local;
  /// ambos precisam apontar para o host alcançável pelo app/emulador.
  static String resolveMediaUrl(String value) {
    final raw = value.trim();
    if (raw.isEmpty || raw.startsWith('asset:')) return raw;

    final base = Uri.tryParse(activeBaseUrl);
    if (base == null || !base.hasScheme || base.host.isEmpty) return raw;
    final origin = Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
    );
    final parsed = Uri.tryParse(raw);
    if (parsed == null) return raw;

    if (!parsed.hasScheme) {
      final path = raw.startsWith('/') ? raw : '/$raw';
      return origin.resolve(path).toString();
    }

    const localHosts = {'localhost', '127.0.0.1', '0.0.0.0'};
    if (localHosts.contains(parsed.host.toLowerCase())) {
      return origin
          .replace(
            path: parsed.path,
            query: parsed.hasQuery ? parsed.query : null,
            fragment: parsed.hasFragment ? parsed.fragment : null,
          )
          .toString();
    }

    return raw;
  }

  // Domínio público do link de "Enviar" de um short e do App Link (Android)
  // / Universal Link (iOS) que abre o app direto nele — mesmo host da API
  // de produção (api-streaming.tvsimbrasil.com.br), não o domínio raiz
  // tvsimbrasil.com.br: ninguém sabe quem serve o apex hoje, então os links
  // reaproveitam este Laravel, que já está em produção com HTTPS. Ver
  // AndroidManifest.xml (intent-filter) e DeepLinkService.
  static const shortsPublicHost = 'api-streaming.tvsimbrasil.com.br';

  static String shortShareUrl(String id) =>
      'https://$shortsPublicHost/shorts/$id';
}
