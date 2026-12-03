import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/progress_entry.dart';
import '../../data/models/progress_history_failure.dart';
import '../providers/catalog_providers.dart';

class ProgressHistoryErrorView extends ConsumerWidget {
  const ProgressHistoryErrorView({
    required this.error,
    required this.buildCache,
    super.key,
  });
  final Object error;
  final Widget Function(List<ProgressEntry>) buildCache;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cached = error is ProgressHistoryFailure
        ? (error as ProgressHistoryFailure).cachedEntries
        : <ProgressEntry>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cached.isEmpty
                    ? 'Não foi possível carregar seu histórico.'
                    : 'Não foi possível atualizar seu histórico. Exibindo dados salvos neste aparelho.',
              ),
              TextButton(
                onPressed: () => ref.invalidate(continueWatchingProvider),
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
        if (cached.isNotEmpty) buildCache(cached),
      ],
    );
  }
}
