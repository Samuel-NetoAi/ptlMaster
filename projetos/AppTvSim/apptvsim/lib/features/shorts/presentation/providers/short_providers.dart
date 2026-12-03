import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import '../../../../app/services/session_service.dart';
import '../../../home/presentation/providers/catalog_providers.dart';

import '../../data/models/short_video.dart';
import '../../data/short_favorites_repository.dart';
import '../../../canais/data/canal_store.dart';
import '../../data/shorts_repository.dart';

/// Busca um short avulso por id — usado pela [ShortDetailPage], aberta por
/// link de compartilhar/App Link/Universal Link (não vem de um feed já
/// carregado, então precisa buscar sozinho).
final shortDetailProvider = FutureProvider.family<ShortVideo, String>((
  ref,
  id,
) {
  return ShortsRepository.instance.getById(id);
});

/// Fonte única de verdade dos favoritos de shorts — antes da auditoria de
/// 2026-08-14, `ExploreTab` e `ShortDetailPage` liam/escreviam
/// armazenamento local direto, cada um com sua própria cópia local em
/// `setState`: favoritar um short na tela de detalhe não refletia na lista
/// já carregada em Explorar, e vice-versa. Compartilhando este provider (no
/// molde de `WatchlistController`), as duas telas sempre leem o mesmo
/// estado.
class ShortFavoritesController extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() {
    ref.watch(libraryScopeProvider);
    if (SessionService.instance.isEnding) return Future.value({});
    final subscription = ShortFavoritesRepository.instance.changes.listen((
      canalId,
    ) {
      if (ref.mounted && canalId == CanalStore.instance.current?.id) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(subscription.cancel);
    return ShortFavoritesRepository.instance.getIds();
  }

  Future<void> toggle(String shortId) async {
    final scope = ref.read(libraryScopeProvider);
    final current = state.value ?? const <String>{};
    final optimistic = {...current};
    optimistic.contains(shortId)
        ? optimistic.remove(shortId)
        : optimistic.add(shortId);
    state = AsyncValue.data(optimistic);
    final updated = await AsyncValue.guard(
      () => ShortFavoritesRepository.instance.toggle(shortId),
    );
    if (ref.mounted && identical(scope, ref.read(libraryScopeProvider))) {
      state = updated;
    }
  }

  bool contains(String shortId) =>
      (state.value ?? const <String>{}).contains(shortId);
}

final shortFavoritesControllerProvider =
    AsyncNotifierProvider<ShortFavoritesController, Set<String>>(
      ShortFavoritesController.new,
    );

final favoriteShortsProvider = FutureProvider<List<ShortVideo>>((ref) async {
  final ids = await ref.watch(shortFavoritesControllerProvider.future);
  final videos = await Future.wait(
    ids.map((id) async {
      try {
        return await ShortsRepository.instance.getFavoriteById(id);
      } on DioException catch (error) {
        if (error.response?.statusCode == 404 ||
            error.response?.statusCode == 410) {
          return null;
        }
        rethrow;
      }
    }),
  );
  return videos.whereType<ShortVideo>().toList();
});
