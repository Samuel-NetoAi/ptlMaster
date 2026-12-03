import 'package:dio/dio.dart';

import 'api_config.dart';
import 'auth_interceptor.dart';

class ApiClient {
  ApiClient._();

  static ApiClient? _instance;
  late final Dio _dio;

  static void init() {
    final client = ApiClient._();
    client._dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.activeBaseUrl,
        connectTimeout: const Duration(
          milliseconds: ApiConfig.connectTimeoutMs,
        ),
        receiveTimeout: const Duration(
          milliseconds: ApiConfig.receiveTimeoutMs,
        ),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );
    client._dio.interceptors.add(AuthInterceptor(dio: client._dio));
    _instance = client;
  }

  static ApiClient get instance {
    assert(_instance != null, 'ApiClient.init() must be called before use.');
    return _instance!;
  }

  Dio get dio => _dio;
}
