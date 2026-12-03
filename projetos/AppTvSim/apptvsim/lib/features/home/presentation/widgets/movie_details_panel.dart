import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../app/network/api_config.dart';
import '../../data/models/content_detail.dart';
import '../../data/models/movie_details_metadata.dart';
import 'content_details_panel.dart';

/// Movie-specific structure. Neutral placeholders keep incomplete sample
/// records useful for layout review without claiming official data.
class MovieDetailsPanel extends StatelessWidget {
  const MovieDetailsPanel({
    super.key,
    required this.content,
    required this.synopsis,
  });
  final ContentDetail content;
  final Widget synopsis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metadata = content.movieDetails;
    final cast = metadata.cast.isNotEmpty
        ? metadata.cast
        : content.cast.map((name) => MoviePerson(name: name)).toList();
    final directors = metadata.directors.isNotEmpty
        ? metadata.directors
        : content.director?.trim().isNotEmpty == true
        ? [MoviePerson(name: content.director!.trim())]
        : const <MoviePerson>[];
    final review = metadata.review;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
    Widget field(String label, String? value) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value?.trim().isNotEmpty == true ? value! : 'A definir',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
    return Column(
      key: const ValueKey('movie-details-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading('Avaliações'),
        if (review == null)
          Row(
            children: [
              Icon(
                Icons.star_outline_rounded,
                color: theme.colorScheme.onSurfaceVariant,
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ainda não disponíveis',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          )
        else ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: review.score.toStringAsFixed(1).replaceAll('.', ','),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(text: ' de 10', style: theme.textTheme.titleMedium),
              ],
            ),
          ),
          Text(
            review.source,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (review.voteCount != null) Text('${review.voteCount} avaliações'),
        ],
        const SizedBox(height: 28),
        _MoviePeopleRow(title: 'Elenco', people: cast, placeholderCount: 5),
        const SizedBox(height: 24),
        _MoviePeopleRow(
          title: 'Direção',
          people: directors,
          placeholderCount: 1,
        ),
        const SizedBox(height: 30),
        heading('Saiba mais'),
        if (metadata.technicalFeatures.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final feature in metadata.technicalFeatures)
                Chip(
                  label: Text(feature),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          )
        else
          Text(
            'Informações técnicas a definir',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 20),
        synopsis,
        const SizedBox(height: 26),
        ContentClassificationDetails(content: content),
        const SizedBox(height: 24),
        field('Idiomas do áudio', metadata.audioLanguages.join(', ')),
        field('Idiomas das legendas', metadata.subtitleLanguages.join(', ')),
        field(
          'Direção',
          directors
              .map((person) => person.name?.trim() ?? '')
              .where((name) => name.isNotEmpty)
              .join(', '),
        ),
        if (content.participants.isNotEmpty)
          field('Participantes', content.participants.join(', ')),
        if (content.producers.isNotEmpty)
          field('Produção', content.producers.join(', ')),
        field('Empresa produtora', content.productionCompany),
        field(
          'Ano de lançamento',
          content.releaseYear > 0 ? '${content.releaseYear}' : null,
        ),
        if (content.genres.isNotEmpty)
          field('Gêneros', content.genres.join(' • ')),
      ],
    );
  }
}

class _MoviePeopleRow extends StatelessWidget {
  const _MoviePeopleRow({
    required this.title,
    required this.people,
    required this.placeholderCount,
  });
  final String title;
  final List<MoviePerson> people;
  final int placeholderCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelHeight = MediaQuery.textScalerOf(context).scale(13) * 2.8;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 82 + 10 + labelHeight,
          child: ListView.separated(
            key: ValueKey('movie-people-$title'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            itemCount: people.isEmpty ? placeholderCount : people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final person = people.isEmpty
                  ? const MoviePerson()
                  : people[index];
              final name = person.name?.trim();
              final label = name?.isNotEmpty == true ? name! : 'Nome a definir';
              return SizedBox(
                width: 94,
                child: Column(
                  children: [
                    Semantics(
                      image: true,
                      label: name?.isNotEmpty == true
                          ? 'Retrato de $name'
                          : 'Retrato a definir',
                      child: ClipOval(
                        child: SizedBox(
                          width: 82,
                          height: 82,
                          child: _MoviePortrait(url: person.portraitUrl),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MoviePortrait extends StatelessWidget {
  const _MoviePortrait({this.url});
  final String? url;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget placeholder() => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Icon(
        Icons.person_outline_rounded,
        size: 38,
        color: colors.onSurfaceVariant,
      ),
    );
    final source = url?.trim() ?? '';
    if (source.isEmpty) return placeholder();
    if (source.startsWith('asset:')) {
      return Image.asset(
        source.substring(6),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }
    return CachedNetworkImage(
      imageUrl: ApiConfig.resolveMediaUrl(source),
      fit: BoxFit.cover,
      placeholder: (_, _) => placeholder(),
      errorWidget: (_, _, _) => placeholder(),
    );
  }
}
