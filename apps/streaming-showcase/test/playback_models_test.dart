import 'package:streaming_showcase/features/player/data/models/playback_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retomada recua dez segundos, respeita início e conteúdo concluído', () {
    for (final (saved, expected) in [
      (0, 0),
      (5, 0),
      (10, 0),
      (11, 1),
      (120, 110),
    ]) {
      final progress = PlaybackProgress(
        positionSeconds: saved,
        completed: false,
      );
      expect(progress.resumePositionSeconds, expected);
      expect(
        progress.positionSeconds,
        saved,
        reason: 'não descontar na posição armazenada',
      );
    }
    expect(
      const PlaybackProgress(
        positionSeconds: 120,
        completed: true,
      ).resumePositionSeconds,
      0,
    );
  });

  test('parses stream url and expiration from playback source', () {
    final source = PlaybackSource.fromJson({
      'stream_url': 'https://example.test/original.m3u8',
      'expires_at': '2026-07-15T15:00:00Z',
    });

    expect(source.streamUrl, 'https://example.test/original.m3u8');
    expect(source.expiresAt, DateTime.parse('2026-07-15T15:00:00Z'));
  });
}
