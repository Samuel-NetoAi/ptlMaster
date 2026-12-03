import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../data/linha_repository.dart';
import '../data/models/linha_post.dart';
import 'widgets/linha_comments_sheet.dart';

/// Curtir/comentar/compartilhar de um post da Linha — usado tanto no feed
/// ([LinhaTab]) quanto no visualizador em tela cheia ([LinhaPostViewerPage]),
/// que mantêm cada um sua própria lista de posts carregados mas precisam do
/// mesmo comportamento otimista de curtida e do mesmo bottom sheet de
/// comentários.
mixin LinhaFeedInteractions<T extends StatefulWidget> on State<T> {
  /// Lista de posts do widget hospedeiro. As mutações abaixo escrevem
  /// direto nessa lista (mesma referência), então o getter deve sempre
  /// devolver o campo `_items` real, não uma cópia.
  List<LinhaPost> get linhaItems;

  Future<void> toggleLinhaLike(int index) async {
    final post = linhaItems[index];
    final optimistic = post.copyWith(
      userLiked: !post.userLiked,
      likesCount: post.likesCount + (post.userLiked ? -1 : 1),
    );
    setState(() => linhaItems[index] = optimistic);
    try {
      final result = await LinhaRepository.instance.toggleLike(post.id);
      if (!mounted ||
          index >= linhaItems.length ||
          linhaItems[index].id != post.id) {
        return;
      }
      // Reconcilia com o valor real do servidor — nunca confia só no
      // incremento/decremento otimista após a resposta chegar.
      setState(() {
        linhaItems[index] = post.copyWith(
          userLiked: result.liked,
          likesCount: result.likesCount,
        );
      });
    } catch (_) {
      if (!mounted ||
          index >= linhaItems.length ||
          linhaItems[index].id != post.id) {
        return;
      }
      setState(() => linhaItems[index] = post);
    }
  }

  void showLinhaSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> openLinhaComments(int index) async {
    final postId = linhaItems[index].id;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B0F0D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => LinhaCommentsSheet(
        postId: postId,
        onCommentsCountChanged: (delta) {
          if (!mounted) return;
          final current = linhaItems.indexWhere((post) => post.id == postId);
          if (current == -1) return;
          setState(() {
            linhaItems[current] = linhaItems[current].copyWith(
              commentsCount: linhaItems[current].commentsCount + delta,
            );
          });
        },
      ),
    );
  }

  Future<void> shareLinhaPost(LinhaPost post) async {
    final text =
        '${post.authorName} na Linha\n'
        'https://tvsimbrasil.com.br/linha/${post.id}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showLinhaSnack('Link copiado.');
  }
}
