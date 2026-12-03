/// Contrato mínimo que um comentário precisa satisfazer para usar o
/// [CommentsSheet] genérico — hoje implementado por `LinhaComment` e
/// `ShortComment`, que têm exatamente os mesmos campos.
abstract interface class SocialComment {
  String get id;
  String? get body;
  bool get isDeleted;
  String get authorName;
  String? get authorAvatarUrl;
  DateTime get createdAt;
  int get likesCount;
  bool get userLiked;
  bool get canDelete;
}
