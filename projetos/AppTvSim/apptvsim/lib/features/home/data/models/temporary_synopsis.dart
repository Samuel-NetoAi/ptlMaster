import 'package:flutter/foundation.dart';

/// Visual preview only; never replaces catalog text in release builds.
abstract final class TemporarySynopsis {
  static String resolve(
    String original, {
    bool episode = false,
    String? contentId,
  }) {
    if (!kDebugMode || !const bool.fromEnvironment('ENABLE_CATALOG_PREVIEWS')) {
      return original;
    }
    if (!episode && contentId == 'c7e9f514-3c85-453c-94ab-1a537581f5c0') {
      return 'Sinopse de demonstração: em Jerusa Defende, histórias de vida '
          'abrem espaço para conversas sobre justiça, coragem e superação. '
          'A cada episódio, convidados compartilham desafios, escolhas e '
          'recomeços em relatos que convidam à reflexão. Com escuta e '
          'acolhimento, o programa apresenta diferentes perspectivas sobre '
          'situações que fazem parte da nossa sociedade e mostra a força de '
          'quem encontra novos caminhos para seguir em frente.';
    }
    final normalized = original.trim().toLowerCase();
    const placeholders = {
      '',
      'teste',
      'serie teste',
      'série teste',
      'filme teste',
      'filme de teste',
      'sinopse teste',
      'sinopse de teste.',
      'sinopse de teste',
      'documentario teste',
      'documentário teste',
    };
    if (!placeholders.contains(normalized)) return original;
    return episode
        ? 'Sinopse de demonstração: neste episódio, histórias e diferentes '
              'pontos de vista dão início a uma conversa sobre escolhas, desafios '
              'e descobertas. Um encontro para conhecer novas experiências e '
              'acompanhar cada detalhe até o final.'
        : 'Sinopse de demonstração: uma jornada de encontros, histórias e '
              'descobertas apresenta personagens que enxergam o mundo de maneiras '
              'diferentes. Entre conversas, desafios e momentos inesperados, cada '
              'experiência revela novas perspectivas sobre a vida e as escolhas '
              'que fazemos. Acompanhe os detalhes dessa história e descubra como '
              'pequenas decisões podem transformar caminhos e aproximar pessoas.';
  }
}
