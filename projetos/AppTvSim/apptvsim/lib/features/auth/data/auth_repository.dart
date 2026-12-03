import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../app/network/api_client.dart';
import '../../../app/network/api_config.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/personal_data_storage.dart';
import '../../../app/services/saved_accounts.dart';

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthRepository {
  AuthRepository._();
  static final instance = AuthRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<void> login({required String email, required String password}) async {
    try {
      final deviceId = await AuthStorage.instance.getOrCreateDeviceId();
      final response = await _dio.post(
        '/auth/login',
        data: {'email': email, 'password': password, 'device_name': deviceId},
        options: Options(extra: {'skipAuth': true}),
      );
      await _saveTokens(response.data['data'] as Map<String, dynamic>);
    } on DioException catch (e, stackTrace) {
      // Simulação exige opt-in explícito e uma API fora de produção.
      // Em release nunca cria uma sessão fictícia.
      if (kDebugMode &&
          const bool.fromEnvironment('ENABLE_OFFLINE_AUTH_TESTING') &&
          ApiConfig.isNonProductionApi &&
          _isConnectionError(e)) {
        await _saveFakeSessionForOfflineTesting();
        return;
      }
      throw AuthException(_extractMessage(e, stackTrace));
    }
  }

  // Sem resposta HTTP nenhuma = servidor inalcançável (connection
  // refused/timeout/DNS). Checar por ausência de response em vez de um
  // enum type específico evita depender de como cada plataforma
  // (Android emulator, iOS, web) classifica a falha de socket subjacente.
  bool _isConnectionError(DioException e) => e.response == null;

  Future<void> _saveFakeSessionForOfflineTesting() {
    return AuthStorage.instance.saveTokens(
      accessToken: 'debug-offline-token',
      refreshToken: 'debug-offline-refresh',
      expiresIn: const Duration(days: 1).inSeconds,
      isAdmin: false,
    );
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      final deviceId = await AuthStorage.instance.getOrCreateDeviceId();
      final response = await _dio.post(
        '/auth/register',
        data: {
          'name': name,
          'email': email,
          'password': password,
          'password_confirmation': passwordConfirmation,
          'device_name': deviceId,
        },
        options: Options(extra: {'skipAuth': true}),
      );
      await _saveTokens(response.data['data'] as Map<String, dynamic>);
    } on DioException catch (e, stackTrace) {
      throw AuthException(_extractMessage(e, stackTrace));
    }
  }

  /// Retorna o e-mail canônico da conta resolvida pelo backend — diferente
  /// de [login], quem chama não digitou e-mail em campo nenhum, mas precisa
  /// dele pra abrir a sessão local (ver LauncherProfileStore).
  Future<String> loginWithGoogle({required String idToken}) =>
      _socialLogin('google', idToken);

  Future<String> loginWithApple({required String idToken}) =>
      _socialLogin('apple', idToken);

  Future<String> _socialLogin(String provider, String idToken) async {
    try {
      final deviceId = await AuthStorage.instance.getOrCreateDeviceId();
      final response = await _dio.post(
        '/auth/social/$provider',
        data: {'id_token': idToken, 'device_name': deviceId},
        options: Options(extra: {'skipAuth': true}),
      );
      final data = response.data['data'] as Map<String, dynamic>;
      await _saveTokens(data);
      return (data['user'] as Map<String, dynamic>)['email'] as String;
    } on DioException catch (e, stackTrace) {
      throw AuthException(_extractMessage(e, stackTrace));
    }
  }

  Future<void> forgotPassword({required String email}) async {
    try {
      await _dio.post(
        '/auth/forgot-password',
        data: {'email': email},
        options: Options(extra: {'skipAuth': true}),
      );
    } on DioException catch (e, stackTrace) {
      throw AuthException(_extractMessage(e, stackTrace));
    }
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      await _dio.post(
        '/auth/reset-password',
        data: {
          'email': email,
          'code': code,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
        options: Options(extra: {'skipAuth': true}),
      );
    } on DioException catch (e, stackTrace) {
      throw AuthException(_extractMessage(e, stackTrace));
    }
  }

  /// Accept only the session returned by our browser-flow completion endpoint.
  Future<void> saveGoogleBrowserSession(Map<String, dynamic> data) =>
      _saveTokens(data);

  Future<void> _saveTokens(Map<String, dynamic> data) async {
    await PersonalDataStorage.instance.initializeLegacyOwner();
    final user = data['user'] as Map<String, dynamic>? ?? {};
    await AuthStorage.instance.saveTokens(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
      expiresIn: data['expires_in'] as int,
      isAdmin: user['is_admin'] as bool? ?? false,
      adminRole: user['admin_role'] as String?,
      accountId: user['id']?.toString(),
      accountEmail: user['email'] as String?,
    );
    try {
      await SavedAccounts.instance.rememberCurrent(
        email: user['email'] as String?,
        name: user['name'] as String?,
        avatarUrl: user['avatar_url'] as String?,
      );
    } catch (_) {}
  }

  String _extractMessage(DioException e, StackTrace stackTrace) {
    // developer.log só surge via DevTools/Observatory (desligado por padrão
    // em build de release) — diferente de debugPrint, que sempre escreve no
    // log do sistema (visível via adb logcat mesmo em produção).
    developer.log(
      '${e.requestOptions.method} ${e.requestOptions.path} '
      'falhou com status ${e.response?.statusCode ?? '-'}',
      name: 'AuthRepository',
      error: e,
      stackTrace: stackTrace,
    );
    try {
      final body = e.response?.data as Map<String, dynamic>?;
      final msg = body?['error']?['message'] as String?;
      if (msg != null && msg.isNotEmpty) return msg;
    } catch (_) {}
    return switch (e.response?.statusCode) {
      401 => 'E-mail ou senha incorretos.',
      422 => 'Verifique os dados informados.',
      _ => 'Erro de conexão. Tente novamente.',
    };
  }
}
