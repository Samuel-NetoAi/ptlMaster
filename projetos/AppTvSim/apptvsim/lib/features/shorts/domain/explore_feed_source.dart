import '../data/models/short_video.dart';

typedef ExploreLikeResult = ({bool liked, int likesCount});

/// Porta de dados da superfície canônica Explorar.
///
/// O feed vertical e suas interações pertencem ao app; o tenant fornece a
/// origem dos shorts. Isso impede a criação de um ExploreTab diferente para
/// cada parceiro e evita que demos locais chamem endpoints da TV Sim.
abstract interface class ExploreFeedSource {
  String get id;
  bool get supportsComments;
  bool get supportsExternalShare;

  Future<ShortsFeedPage> getFeed({String? cursor, int perPage = 10});

  Future<ExploreLikeResult> toggleLike(String shortId);

  Future<void> registerView(String shortId);

  /// Botão de segurança do Explorar.
  Future<void> setInterest(
    String shortId, {
    required bool interested,
    String? reason,
    String? note,
  });

  Future<void> reportShort(String shortId, String reason);

  /// "Desfazer" depois de um toque acidental.
  Future<void> clearInterest(String shortId);

  Future<void> withdrawReport(String shortId);
}
