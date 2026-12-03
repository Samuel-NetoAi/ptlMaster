import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../domain/canal.dart';

/// `GET /canais` (grid inicial, pré-login) e as duas rotas de resolução
/// usadas por revalidação de branding e deep link — todas públicas
/// (`security: []` no contrato), sem exigir `Authorization` nem `X-Canal`.
class CanaisRepository {
  CanaisRepository._();
  static final instance = CanaisRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Options get _publicOptions =>
      Options(extra: const {'skipAuth': true, 'skipCanal': true});

  Future<List<Canal>> listCanais() async {
    final response = await _dio.get('/canais', options: _publicOptions);
    final data = response.data['data'] as List;
    return data.map((e) => Canal.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Revalida branding de um canal já selecionado (por uuid ou slug) ou
  /// resolve o canal de um link novo (`/c/{slug}/shorts/{id}`). `null` em
  /// qualquer falha (rede ou 404) — quem chama decide o fallback.
  Future<Canal?> getCanal(String idOrSlug) async {
    try {
      final response = await _dio.get(
        '/canais/$idOrSlug',
        options: _publicOptions,
      );
      return Canal.fromJson(response.data['data'] as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Fallback pra deep link de short no formato antigo (sem slug no path) —
  /// devolve o canal dono do conteúdo. `null` se o conteúdo não existe, não
  /// está publicado, ou o canal está inativo/privado (o backend não
  /// distingue os casos, pra não vazar existência de conteúdo privado).
  Future<ResolvedContent?> resolveContent(String uuid) async {
    try {
      final response = await _dio.get(
        '/resolve/content/$uuid',
        options: _publicOptions,
      );
      return ResolvedContent.fromJson(
        response.data['data'] as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }
}
