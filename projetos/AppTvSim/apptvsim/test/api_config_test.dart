import 'package:apptvsim/app/network/api_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiConfig.resolveMediaUrl', () {
    const apiOrigin = 'https://api-streaming.tvsimbrasil.com.br';

    test('resolve caminho de storage contra o host ativo da API', () {
      expect(
        ApiConfig.resolveMediaUrl('/storage/images/content/capa.webp'),
        '$apiOrigin/storage/images/content/capa.webp',
      );
      expect(
        ApiConfig.resolveMediaUrl('storage/images/content/capa.webp'),
        '$apiOrigin/storage/images/content/capa.webp',
      );
    });

    test('substitui host local persistido pelo host ativo da API', () {
      expect(
        ApiConfig.resolveMediaUrl(
          'http://localhost:8000/storage/images/content/capa.webp',
        ),
        '$apiOrigin/storage/images/content/capa.webp',
      );
    });

    test('preserva assets e URLs externas válidas', () {
      expect(
        ApiConfig.resolveMediaUrl('asset:assets/images/capa.webp'),
        'asset:assets/images/capa.webp',
      );
      expect(
        ApiConfig.resolveMediaUrl('https://cdn.example.com/capa.webp'),
        'https://cdn.example.com/capa.webp',
      );
    });
  });
}
