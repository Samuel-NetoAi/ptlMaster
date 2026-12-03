// Opt-in exclusivo pelo orquestrador LAB. Nunca utiliza ApiConfig como destino.
import 'dart:io';
import 'package:apptvsim/app/network/api_client.dart';
import 'package:apptvsim/app/services/auth_storage.dart';
import 'package:apptvsim/app/services/active_account_profile.dart';
import 'package:apptvsim/features/player/data/player_repository.dart';
import 'package:apptvsim/features/player/data/playback_progress_storage.dart';
import 'package:dio/io.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final enabled = Platform.environment['E4_LAB_CLIENTS'] == '1';
  // Construído antes do binding que bloqueia HTTP nos testes de widgets.
  final client = enabled ? HttpClient() : null;
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Flutter repository real + OTT + Laravel isolado: mesmo progresso versionado',
    () async {
      const base = 'http://127.0.0.1:18011/api';
      final profile = Platform.environment['E4_PROFILE_ID']!;
      final content = Platform.environment['E4_CONTENT_ID']!;
      final phase = Platform.environment['E4_PHASE'];
      expect(RegExp(r'^[0-9a-f-]{36}$').hasMatch(profile), true);
      expect(RegExp(r'^[0-9a-f-]{36}$').hasMatch(content), true);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      ApiClient.init();
      final dio = ApiClient.instance.dio;
      dio.interceptors.clear();
      dio.options.baseUrl = base;
      dio.options.headers['X-Canal'] = 'tv-sim-brasil';
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => client!,
      );
      final login = await dio.post(
        '/auth/login',
        data: {
          'email': 'lab@tvsim.test',
          'password': 'Lab-12345',
          'device_name':
              'e4-flutter-$phase-${DateTime.now().microsecondsSinceEpoch}',
        },
      );
      final auth = login.data['data'] as Map;
      await AuthStorage.instance.saveTokens(
        accessToken: auth['access_token'] as String,
        refreshToken: auth['refresh_token'] as String,
        expiresIn: 3600,
        accountId: (auth['user'] as Map)['id'] as String,
        accountEmail: 'lab@tvsim.test',
        isAdmin: false,
      );
      await ActiveAccountProfile.select(profile, false);
      dio.options.headers['Authorization'] = 'Bearer ${auth['access_token']}';
      dio.options.headers['X-Profile'] = profile;
      try {
        final before = await dio.get('/progress/$content');
        expect(
          before.data['data']['progress']['position_seconds'],
          phase == 'flutter-write' ? 100 : 10,
        );
        final repository = PlayerRepository.instance;
        final playback = await repository.beginExplicitPlayback(
          content,
          canalId: 'tv-sim-brasil',
        );
        await repository.saveProgress(
          contentId: content,
          positionSeconds: phase == 'flutter-write' ? 300 : 20,
          durationSeconds: 600,
          completed: false,
          canalId: 'tv-sim-brasil',
          playbackId: playback,
        );
        final local = (await PlaybackProgressStorage.instance.read(
          canalId: 'tv-sim-brasil',
        )).last;
        expect(local['pending'], false);
        final after = await dio.get('/progress/$content');
        expect(
          after.data['data']['progress']['position_seconds'],
          phase == 'flutter-write' ? 300 : 20,
        );
        expect(
          after.data['data']['progress']['revision'],
          before.data['data']['progress']['revision'] + 1,
        );
      } finally {
        await dio.post('/auth/logout');
        dio.close(force: true);
      }
    },
    skip: !enabled,
  );
}
