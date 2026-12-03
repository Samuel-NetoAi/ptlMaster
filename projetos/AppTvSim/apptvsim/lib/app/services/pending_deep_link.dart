/// Guarda o destino (short ou VOD) recebido por App Link/Universal Link
/// enquanto o usuário ainda não está autenticado — [DeepLinkService] escreve,
/// [postAuthNavigation] lê e limpa depois do login/cadastro/splash.
/// Holder estático simples, mesmo padrão de singleton hand-rolled já usado
/// no projeto (`AuthStorage.instance`, `ShortsRepository.instance`).
class PendingDeepLink {
  PendingDeepLink._();

  static String? shortId;
  static String? contentId;
  static bool get hasPending => shortId != null || contentId != null;
  static void clear() {
    shortId = null;
    contentId = null;
  }
}
