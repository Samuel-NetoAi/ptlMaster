import 'dart:convert';
import 'dart:typed_data';

import 'package:apptvsim/features/home/data/live_schedule_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScheduleAdapter implements HttpClientAdapter {
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      jsonEncode({
        'data': [
          {
            'id': 'movie',
            'type': 'conteudo',
            'day_of_week': 1,
            'start_time': '20:30',
            'end_time': '22:30',
            'content': {
              'id': 'content-1',
              'title': 'Cinema Especial',
              'type': 'movie',
              'thumbnail_url': 'https://example.com/capa.jpg',
            },
            'episode': null,
          },
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('consulta /schedule e repassa o filtro opcional de dia', () async {
    final adapter = _ScheduleAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;
    final repository = LiveScheduleRepository.withDio(dio);

    final schedule = await repository.fetchSchedule(day: 1);

    expect(adapter.request?.path, '/schedule');
    expect(adapter.request?.queryParameters, {'day': 1});
    expect(schedule.blocks.single.title, 'Cinema Especial');
  });
}
