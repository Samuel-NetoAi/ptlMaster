import 'dart:developer' as developer;

import 'package:dio/dio.dart';

import '../../../app/network/api_client.dart';
import '../../canais/data/canais_repository.dart';
import '../../canais/data/canal_store.dart';
import 'models/short_video.dart';

class ShortsRepository {
  ShortsRepository._();

  static final instance = ShortsRepository._();

  Dio get _dio => ApiClient.instance.dio;

  Future<ShortsFeedPage> getFeed({String? cursor, int perPage = 10}) async {
    try {
      final queryParams = <String, dynamic>{'limit': perPage};
      if (cursor != null) queryParams['cursor'] = cursor;
      final response = await _dio.get(
        '/shorts/feed',
        queryParameters: queryParams,
      );
      final page = ShortsFeedPage.fromJson(
        response.data as Map<String, dynamic>,
      );
      return page;
    } catch (error, stackTrace) {
      developer.log(
        'Falha ao carregar feed de shorts.',
        name: 'ShortsRepository',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Busca um short avulso (aberto por link de compartilhar, fora do feed
  /// já carregado). Tenta primeiro com o canal já ativo — o caminho comum,
  /// sem custo extra, cobre navegação normal dentro do app. Se falhar
  /// (canal ausente/errado — ex.: chegou aqui por um App Link cujo Android
  /// encaminhou a Intent direto pro GoRouter, por cima do
  /// DeepLinkService), resolve o canal dono do conteúdo via
  /// `/resolve/content` e tenta de novo — assim funciona não importa como
  /// a rota foi alcançada.
  Future<ShortVideo> getById(String id) async {
    try {
      return await _fetchById(id);
    } catch (_) {
      final resolved = await CanaisRepository.instance.resolveContent(id);
      if (resolved == null) rethrow;
      await CanalStore.instance.select(resolved.canal);
      return _fetchById(id);
    }
  }

  Future<ShortVideo> _fetchById(String id) async {
    final response = await _dio.get('/shorts/$id');
    return ShortVideo.fromJson(response.data['data'] as Map<String, dynamic>);
  }

  /// Favoritos do canal ativo não devem trocar de canal ao falhar.
  Future<ShortVideo> getFavoriteById(String id) => _fetchById(id);

  Future<({bool liked, int likesCount})> toggleLike(String shortId) async {
    final response = await _dio.post('/shorts/$shortId/like');
    final data = response.data['data'] as Map<String, dynamic>;
    return (
      liked: data['liked'] as bool? ?? false,
      likesCount: data['likes_count'] as int? ?? 0,
    );
  }

  /// "Tenho interesse" / "Não tenho interesse" (botão de segurança).
  /// [reason] (só em "não tenho interesse"): `video`, `topic` ou `program`.
  Future<void> setInterest(
    String shortId, {
    required bool interested,
    String? reason,
    String? note,
  }) => _dio.put(
    '/shorts/$shortId/interest',
    data: {
      'value': interested ? 'interested' : 'not_interested',
      'reason': ?reason,
      'note': ?note,
    },
  );

  /// Desfaz o interesse/desinteresse (toque acidental).
  Future<void> clearInterest(String shortId) =>
      _dio.delete('/shorts/$shortId/interest');

  /// Retira a denúncia, se a equipe ainda não revisou.
  Future<void> withdrawReport(String shortId) =>
      _dio.delete('/shorts/$shortId/report');

  /// Denúncia do Short em si; [reason] é um dos códigos de
  /// `ShortReportReason`.
  Future<void> reportShort(String shortId, String reason) =>
      _dio.post('/shorts/$shortId/report', data: {'reason': reason});

  /// Fire-and-forget: assistir um short não pode travar por causa de uma
  /// métrica, então a falha é só logada em vez de propagada ao chamador.
  Future<void> registerView(String shortId) async {
    try {
      await _dio.post('/shorts/$shortId/view');
    } catch (error, stackTrace) {
      developer.log(
        'Falha ao registrar view de short.',
        name: 'ShortsRepository',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
