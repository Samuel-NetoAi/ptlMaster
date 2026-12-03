import 'package:flutter/material.dart';

import '../../../../app/widgets/content_rating_badge.dart';
import '../../data/models/content_detail.dart';

class ContentDetailTabs extends StatelessWidget {
  const ContentDetailTabs({
    super.key,
    required this.hasEpisodesTab,
    required this.detailsSelected,
    required this.onSelectDetails,
    this.hasRelatedTab = false,
  });

  final bool hasEpisodesTab;
  final bool hasRelatedTab;
  final bool detailsSelected;
  final ValueChanged<bool> onSelectDetails;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget tab(String label, bool selected, VoidCallback onTap) => Semantics(
      selected: selected,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? colors.primary : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: selected
                ? colors.onSurface
                : colors.onSurfaceVariant,
            textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: .6,
            ),
          ),
          child: Text(label),
        ),
      ),
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (hasEpisodesTab) ...[
              tab('EPISÓDIOS', !detailsSelected, () => onSelectDetails(false)),
              const SizedBox(width: 8),
            ],
            tab(
              hasRelatedTab ? 'Detalhes' : 'DETALHES',
              detailsSelected,
              () => onSelectDetails(true),
            ),
            if (hasRelatedTab) ...[
              const SizedBox(width: 8),
              tab(
                'Relacionado',
                !detailsSelected,
                () => onSelectDetails(false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ContentDetailsPanel extends StatelessWidget {
  const ContentDetailsPanel({super.key, required this.content});
  final ContentDetail content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final credits = <(String, String)>[
      ('Direção', content.director?.trim() ?? ''),
      ('Elenco', content.cast.join(', ')),
      ('Participantes', content.participants.join(', ')),
      ('Produção', content.producers.join(', ')),
      ('Empresa produtora', content.productionCompany?.trim() ?? ''),
    ].where((entry) => entry.$2.trim().isNotEmpty).toList();
    Widget field(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in credits) field(entry.$1, entry.$2),
        if (credits.isEmpty)
          field('Ficha técnica', 'Informações ainda não disponíveis.'),
        field(
          'Ano de lançamento',
          content.releaseYear > 0 ? '${content.releaseYear}' : 'Não informado',
        ),
        if (content.genres.isNotEmpty)
          field('Gêneros', content.genres.join(' • ')),
        ContentClassificationDetails(content: content),
      ],
    );
  }
}

class ContentClassificationDetails extends StatelessWidget {
  const ContentClassificationDetails({super.key, required this.content});
  final ContentDetail content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rating = ContentRatingBadge.normalize(content.rating);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Classificação de conteúdo', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        Row(
          children: [
            if (rating != null) ...[
              ContentRatingBadge(rating: rating, size: 30),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                rating == null
                    ? 'Classificação não informada'
                    : rating == 'L'
                    ? 'Livre para todos os públicos'
                    : 'Não recomendado para menores de $rating anos',
              ),
            ),
          ],
        ),
        if (content.ratingDescriptors.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'O que o programa contém',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final descriptor in content.ratingDescriptors)
                Chip(label: Text(descriptor)),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (content.ratingReason?.trim().isNotEmpty == true)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sobre a classificação',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                content.ratingReason!.trim(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          )
        else if (content.ratingDescriptors.isEmpty)
          Text(
            'Os motivos da classificação ainda não foram informados.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
