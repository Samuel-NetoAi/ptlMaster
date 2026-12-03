import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../domain/live_schedule.dart';
import '../domain/live_schedule_source.dart';

class LiveScheduleRepository implements LiveScheduleSource {
  LiveScheduleRepository._() : _dioOverride = null;

  LiveScheduleRepository.withDio(Dio dio) : _dioOverride = dio;

  static final instance = LiveScheduleRepository._();

  final Dio? _dioOverride;

  Dio get _dio => _dioOverride ?? ApiClient.instance.dio;

  @override
  Future<LiveSchedule> fetchSchedule({int? day}) async {
    try {
      final response = await _dio.get(
        '/schedule',
        queryParameters: day == null ? null : {'day': day},
      );
      final payload = response.data;
      if (payload is! Map<String, dynamic>) {
        throw const LiveScheduleFormatException(
          'Resposta inválida ao carregar a programação.',
        );
      }
      return LiveSchedule.fromJson(payload['data']);
    } catch (error, stackTrace) {
      developer.log(
        'GET /schedule falhou',
        name: 'LiveScheduleRepository',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
