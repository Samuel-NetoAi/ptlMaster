import 'package:dio/dio.dart';

import '../router/app_router.dart';
import '../services/auth_storage.dart';
import '../services/active_account_profile.dart';
import '../services/session_service.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/canais/data/canal_store.dart';

enum _RefreshOutcome { refreshed, invalidSession, unavailable }

class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.dio});

  final Dio dio;

  /// Dio isolado (sem [AuthInterceptor]) usado só pra chamada de refresh.
  /// `dio` tem este mesmo interceptor anexado — se o refresh também
  /// responder 401 (refresh token expirado/inválido, ex.: banco recriado),
  /// uma request feita com `dio` reentraria neste onError, que ficaria
  /// esperando o próprio `_refreshing` que ainda está em andamento: deadlock
  /// (a requisição original nunca resolve, nem sucesso nem erro). Reproduzido
  /// isoladamente em 2026-07-20 antes desta correção.
  ///
  /// Reaproveita o `httpClientAdapter` de `dio` (mesmo transporte, sem os
  /// interceptors) — sem isso, testes que injetam um adapter fake em `dio`
  /// veem o refresh tentar uma chamada de rede de verdade e falhar.
  late final Dio _refreshDio = Dio(dio.options.copyWith())
    ..httpClientAdapter = dio.httpClientAdapter;

  /// Refresh em voo compartilhado entre requisições concorrentes. Sem isso,
  /// dois 401s quase simultâneos (ex.: Home dispara 5 chamadas em paralelo)
  /// faziam só o primeiro tentar refresh — os demais caíam direto no
  /// handler.next(err) sem retry, mesmo o token sendo renovado com sucesso
  /// milissegundos depois.
  Future<_RefreshOutcome>? _refreshing;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.extra.putIfAbsent(
      'sessionRevision',
      () => SessionService.instance.revision,
    );
    if (options.extra['skipAuth'] != true) {
      if (!SessionService.instance.isCurrent(
        options.extra['sessionRevision'] as int,
      )) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
            message: 'Sessão encerrada.',
          ),
        );
        return;
      }
      final token = await AuthStorage.instance.getAccessToken();
      if (!SessionService.instance.isCurrent(
        options.extra['sessionRevision'] as int,
      )) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
            message: 'Sessão encerrada.',
          ),
        );
        return;
      }
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
        final profile = await ActiveAccountProfile.id();
        if (profile != null) {
          options.headers.putIfAbsent('X-Profile', () => profile);
        }
        if (!SessionService.instance.isCurrent(
          options.extra['sessionRevision'] as int,
        )) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.cancel,
            ),
          );
          return;
        }
      }
    }
    // Rotas que não pedem X-Canal (auth, user/profile, communities, linha)
    // simplesmente ignoram o header extra — não precisa de um flag de opt-out
    // por request, igual ao skipAuth acima.
    final canal = CanalStore.instance.current;
    if (canal != null && options.extra['skipCanal'] != true) {
      options.headers['X-Canal'] = canal.id;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // Login, cadastro e recuperação de senha usam `skipAuth`: um 401 nessas
    // rotas é a resposta final da própria ação, não um access token expirado.
    // Tentar refresh aqui reenviava o POST de login com a mesma senha e podia
    // consumir todo o rate limit a partir de um único toque.
    if (err.response?.statusCode != 401 ||
        err.requestOptions.extra['skipAuth'] == true ||
        err.requestOptions.extra['skipRefresh'] == true ||
        !SessionService.instance.isCurrent(
          err.requestOptions.extra['sessionRevision'] as int,
        )) {
      handler.next(err);
      return;
    }

    // Uma requisição que já foi retentada uma vez após um refresh
    // bem-sucedido (flag setada logo abaixo) e voltou 401 de novo não tenta
    // outro ciclo de refresh — sem este guard, `dio.fetch(opts)` reentra
    // neste mesmo `onError` (mesma instância de `dio`, ver `_refreshDio`
    // acima) e, se o refresh "tiver sucesso" de novo enquanto a requisição
    // original continuar 401 (ex.: token revogado por logout concorrente em
    // outro device), o ciclo se repete sem teto. Achado de alta severidade
    // da auditoria de 2026-08-14.
    if (err.requestOptions.extra['retried'] == true) {
      handler.next(err);
      return;
    }

    // Só quem encontra _refreshing == null "possui" este ciclo de refresh:
    // é quem inicia a chamada de fato e quem decide se desloga em caso de
    // falha. As demais requisições concorrentes só aguardam o mesmo Future.
    final owner = _refreshing == null;
    final refreshing = _refreshing ??= _tryRefresh();
    final refreshed = await refreshing;
    if (owner) _refreshing = null;
    if (!SessionService.instance.isCurrent(
      err.requestOptions.extra['sessionRevision'] as int,
    )) {
      handler.next(err);
      return;
    }

    if (refreshed == _RefreshOutcome.refreshed) {
      final token = await AuthStorage.instance.getAccessToken();
      final opts = err.requestOptions
        ..headers['Authorization'] = 'Bearer $token'
        ..extra['retried'] = true;
      try {
        final response = await dio.fetch(opts);
        handler.resolve(response);
        return;
      } catch (_) {}
    } else if (owner && refreshed == _RefreshOutcome.invalidSession) {
      await SessionService.instance.endSession();
      _redirectToLogin();
    }

    handler.next(err);
  }

  Future<_RefreshOutcome> _tryRefresh() async {
    final revision = SessionService.instance.revision;
    try {
      final refreshToken = await AuthStorage.instance.getRefreshToken();
      if (!SessionService.instance.isCurrent(revision)) {
        return _RefreshOutcome.unavailable;
      }
      if (refreshToken == null || refreshToken.isEmpty) {
        return _RefreshOutcome.invalidSession;
      }
      final response = await _refreshDio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = response.data['data'] as Map<String, dynamic>;
      final accessToken = data['access_token'] as String;
      final expiresIn = data['expires_in'] as int;
      // Resposta incompleta não comprova revogação e não deve sobrescrever
      // credenciais válidas com dados inválidos.
      if (accessToken.isEmpty || expiresIn <= 0) {
        return _RefreshOutcome.unavailable;
      }
      if (!SessionService.instance.isCurrent(revision)) {
        return _RefreshOutcome.unavailable;
      }
      await AuthStorage.instance.saveTokens(
        accessToken: accessToken,
        // O backend renova só o access token do mesmo dispositivo.
        refreshToken: refreshToken,
        expiresIn: expiresIn,
      );
      return _RefreshOutcome.refreshed;
    } on DioException catch (error) {
      // Contrato de AuthController::refresh: 401 é token inválido/expirado;
      // 403 é conta suspensa. Rede, 429 e 5xx não invalidam a sessão.
      if (!SessionService.instance.isCurrent(revision)) {
        return _RefreshOutcome.unavailable;
      }
      final status = error.response?.statusCode;
      return status == 401 || status == 403
          ? _RefreshOutcome.invalidSession
          : _RefreshOutcome.unavailable;
    } catch (_) {
      // Falha de armazenamento ou de formato também permite nova tentativa.
      return _RefreshOutcome.unavailable;
    }
  }

  void _redirectToLogin() {
    AppRouter.router.go(LoginPage.routeName);
  }
}
