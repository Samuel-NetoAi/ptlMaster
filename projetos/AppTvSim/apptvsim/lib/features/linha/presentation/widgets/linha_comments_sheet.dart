import 'package:flutter/material.dart';

import 'package:apptvsim/features/comments/comments_sheet.dart';

import '../../data/linha_comments_repository.dart';
import '../../data/models/linha_comment.dart';

/// Bottom sheet de comentários de um post da Linha — implementação
/// compartilhada com os Shorts em [CommentsSheet] (curtir, apagar o
/// próprio, denunciar o de terceiros).
///
/// [onCommentsCountChanged] é chamado a cada criação/remoção bem-sucedida
/// (+1/-1) pra o card do feed atualizar o número ao lado do ícone sem
/// esperar o próximo reload.
class LinhaCommentsSheet extends StatelessWidget {
  const LinhaCommentsSheet({
    super.key,
    required this.postId,
    required this.onCommentsCountChanged,
  });

  final String postId;
  final ValueChanged<int> onCommentsCountChanged;

  @override
  Widget build(BuildContext context) {
    return CommentsSheet<LinhaComment>(
      fetchComments: () =>
          LinhaCommentsRepository.instance.fetchComments(postId),
      toggleLike: (comment) =>
          LinhaCommentsRepository.instance.toggleLike(comment.id),
      deleteComment: (comment) =>
          LinhaCommentsRepository.instance.deleteComment(comment.id),
      reportComment: (commentId, reason) => LinhaCommentsRepository.instance
          .reportComment(commentId: commentId, reason: reason),
      createComment: (body) async {
        await LinhaCommentsRepository.instance.createComment(
          postId: postId,
          body: body,
        );
      },
      applyLikeResult: (comment, {required userLiked, required likesCount}) =>
          comment.copyWith(userLiked: userLiked, likesCount: likesCount),
      onCommentsCountChanged: onCommentsCountChanged,
    );
  }
}
