import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../../app/services/shared_content_link.dart';

class ContentShareRepository {
  ContentShareRepository({Dio? dio}) : _client = dio;
  static final instance = ContentShareRepository();
  final Dio? _client;

  Future<Uri> getLink(String contentId, {required String canalSlug}) async {
    // A rota só existe após a implantação: não fabricar links quebrados no app.
    final response = await (_client ?? ApiClient.instance.dio).get(
      '/share/content/${Uri.encodeComponent(contentId)}',
      options: Options(extra: const {'skipAuth': true, 'skipCanal': true}),
    );
    final raw = response.data['data']['url'];
    final uri = raw is String ? Uri.tryParse(raw) : null;
    final link = uri == null ? null : SharedContentLink.parse(uri);
    if (link == null ||
        link.isShort ||
        link.id != contentId ||
        link.canalSlug != canalSlug ||
        uri!.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('Link de compartilhamento indisponível.');
    }
    return uri;
  }
}
