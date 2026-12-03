import 'package:flutter/material.dart';

import 'package:apptvsim/app/widgets/initials_avatar.dart';
import 'package:apptvsim/app/widgets/skeleton.dart';
import 'package:apptvsim/features/linha/data/models/linha_post.dart'
    show linhaRelativeTime;
import 'package:apptvsim/features/linha/presentation/widgets/linha_media.dart';

import 'social_comment.dart';

typedef LikeResult = ({bool liked, int likesCount});

/// Bottom sheet de comentários (curtir, apagar o próprio, denunciar o de
/// terceiros) — compartilhada entre Linha e Shorts, que têm o mesmo fluxo
/// de comentários sobre modelos/repositórios próprios (por isso as
/// operações de dados entram como funções, não como uma dependência direta
/// de um repositório concreto).
class CommentsSheet<C extends SocialComment> extends StatefulWidget {
  const CommentsSheet({
    super.key,
    required this.fetchComments,
    required this.toggleLike,
    required this.deleteComment,
    required this.reportComment,
    required this.createComment,
    required this.applyLikeResult,
    this.onCommentsCountChanged,
    this.formatLikeCount,
  });

  final Future<List<C>> Function() fetchComments;
  final Future<LikeResult> Function(C comment) toggleLike;
  final Future<void> Function(C comment) deleteComment;
  final Future<void> Function(String commentId, String reason) reportComment;
  final Future<void> Function(String body) createComment;

  /// Aplica o resultado de [toggleLike] num comentário — cada modelo tem
  /// seu próprio `copyWith`, então quem sabe montar isso é o call site.
  final C Function(
    C comment, {
    required bool userLiked,
    required int likesCount,
  })
  applyLikeResult;

  /// Chamado com +1/-1 a cada criação/remoção bem-sucedida, pra quem abriu
  /// a sheet atualizar o contador sem esperar o próximo reload. Opcional.
  final ValueChanged<int>? onCommentsCountChanged;

  /// Formata a contagem de curtidas exibida no botão (padrão: número cru).
  final String Function(int count)? formatLikeCount;

  @override
  State<CommentsSheet<C>> createState() => _CommentsSheetState<C>();
}

class _CommentsSheetState<C extends SocialComment>
    extends State<CommentsSheet<C>> {
  final _controller = TextEditingController();
  late Future<List<C>> _future;
  List<C> _comments = const [];
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _future = _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<List<C>> _loadComments() async {
    final comments = await widget.fetchComments();
    if (mounted) {
      setState(() => _comments = comments);
    } else {
      _comments = comments;
    }
    return comments;
  }

  Future<void> _toggleCommentLike(C comment) async {
    try {
      final result = await widget.toggleLike(comment);
      if (!mounted) return;
      setState(() {
        _comments = _comments
            .map(
              (item) => item.id == comment.id
                  ? widget.applyLikeResult(
                      item,
                      userLiked: result.liked,
                      likesCount: result.likesCount,
                    )
                  : item,
            )
            .toList();
      });
    } catch (_) {
      _showCommentError('Não foi possível curtir o comentário.');
    }
  }

  Future<void> _deleteComment(C comment) async {
    if (!comment.canDelete) return;

    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cs.surface,
        title: Text(
          'Apagar comentário?',
          style: TextStyle(color: cs.onSurface),
        ),
        content: Text(
          'Essa ação não pode ser desfeita.',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Apagar',
              style: TextStyle(color: cs.error, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.deleteComment(comment);
      if (!mounted) return;
      setState(() {
        _comments = _comments.where((item) => item.id != comment.id).toList();
      });
      widget.onCommentsCountChanged?.call(-1);
    } catch (_) {
      _showCommentError('Não foi possível apagar o comentário.');
    }
  }

  Future<void> _reportComment(C comment) async {
    if (comment.canDelete) return;

    final cs = Theme.of(context).colorScheme;
    const reasons = [
      ('spam', 'Spam'),
      ('offensive', 'Conteúdo ofensivo'),
      ('harassment', 'Assédio ou bullying'),
      ('other', 'Outro motivo'),
    ];

    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cs.surface,
        title: Text(
          'Denunciar comentário',
          style: TextStyle(color: cs.onSurface),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (value, label) in reasons)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label, style: TextStyle(color: cs.onSurface)),
                onTap: () => Navigator.of(dialogContext).pop(value),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;

    try {
      await widget.reportComment(comment.id, reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Comentário denunciado. Vamos analisar.'),
          ),
        );
    } catch (_) {
      _showCommentError('Não foi possível denunciar o comentário.');
    }
  }

  void _showCommentError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    final body = _controller.text.trim();
    if (body.isEmpty || _posting) return;

    setState(() => _posting = true);
    try {
      await widget.createComment(body);
      _controller.clear();
      setState(() {
        _future = _loadComments();
      });
      widget.onCommentsCountChanged?.call(1);
    } catch (_) {
      _showCommentError('Não foi possível enviar o comentário.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
              child: Row(
                children: [
                  const Text(
                    'Comentários',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<C>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 6,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      itemBuilder: (_, _) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SkeletonBox(
                              width: 36,
                              height: 36,
                              borderRadius: 18,
                              dark: true,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SkeletonBox(
                                    width: 110,
                                    height: 13,
                                    borderRadius: 4,
                                    dark: true,
                                  ),
                                  const SizedBox(height: 8),
                                  const SkeletonBox(
                                    height: 13,
                                    borderRadius: 4,
                                    dark: true,
                                  ),
                                  const SizedBox(height: 5),
                                  SkeletonBox(
                                    width:
                                        MediaQuery.sizeOf(context).width * 0.48,
                                    height: 13,
                                    borderRadius: 4,
                                    dark: true,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Não foi possível carregar os comentários.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    );
                  }

                  // `_comments` já está sincronizado com o servidor neste
                  // ponto: `_loadComments` sempre atualiza esse estado antes
                  // de completar o future, e curtir/apagar mantêm em dia.
                  // Nunca cair pra `snapshot.data` aqui — senão uma lista
                  // que esvaziou de verdade (ex.: apagou o único comentário)
                  // voltaria a mostrar o resultado velho e cacheado.
                  final comments = _comments;
                  if (comments.isEmpty) {
                    return const Center(
                      child: Text(
                        'Seja o primeiro a comentar.',
                        style: TextStyle(color: Colors.white70),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    itemCount: comments.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    itemBuilder: (context, index) {
                      final comment = comments[index];
                      return _CommentTile<C>(
                        comment: comment,
                        formatLikeCount: widget.formatLikeCount,
                        onLikeTap: comment.isDeleted
                            ? null
                            : () => _toggleCommentLike(comment),
                        onDeleteTap: comment.canDelete
                            ? () => _deleteComment(comment)
                            : null,
                        onReportTap: (comment.isDeleted || comment.canDelete)
                            ? null
                            : () => _reportComment(comment),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, 10, 14, bottomInset + 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Adicionar comentário',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                        filled: true,
                        fillColor: Theme.of(context).colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filled(
                    onPressed: _posting ? null : _submit,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF17C984),
                      disabledBackgroundColor: const Color(0xFF315244),
                    ),
                    icon: _posting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            color: Color(0xFF0B0F0D),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentTile<C extends SocialComment> extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.onLikeTap,
    required this.onDeleteTap,
    required this.onReportTap,
    this.formatLikeCount,
  });

  final C comment;
  final VoidCallback? onLikeTap;
  final VoidCallback? onDeleteTap;
  final VoidCallback? onReportTap;
  final String Function(int count)? formatLikeCount;

  @override
  Widget build(BuildContext context) {
    if (comment.isDeleted) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InitialsAvatar(
              radius: 18,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              icon: Icons.person_off_outlined,
              iconSize: 18,
              iconColor: Colors.white.withValues(alpha: 0.4),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '[comentário removido]',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final likeLabel = comment.likesCount > 0
        ? (formatLikeCount ?? (n) => '$n')(comment.likesCount)
        : 'Curtir';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinhaAvatar(url: comment.authorAvatarUrl, radius: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comment.authorName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        comment.body ?? '',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        linhaRelativeTime(comment.createdAt),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 17),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CommentActionButton(
                        icon: comment.userLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        label: likeLabel,
                        color: comment.userLiked
                            ? const Color(0xFFFF5169)
                            : Colors.white.withValues(alpha: 0.68),
                        onTap: onLikeTap!,
                      ),
                      if (onDeleteTap != null) ...[
                        const SizedBox(width: 10),
                        _CommentActionButton(
                          icon: Icons.delete_outline_rounded,
                          label: 'Apagar',
                          color: Colors.white.withValues(alpha: 0.68),
                          onTap: onDeleteTap!,
                        ),
                      ],
                      if (onReportTap != null) ...[
                        const SizedBox(width: 10),
                        _CommentActionButton(
                          icon: Icons.flag_outlined,
                          label: 'Denunciar',
                          color: Colors.white.withValues(alpha: 0.68),
                          onTap: onReportTap!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentActionButton extends StatelessWidget {
  const _CommentActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 17),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
