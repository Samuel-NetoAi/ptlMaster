import '../features/home/data/models/content_card.dart';
import '../features/home/data/models/home_catalog_classification.dart';
import '../features/home/domain/search_catalog_source.dart';

const demoCatalog = <ContentCard>[
  ContentCard(
    id: 'orbit',
    title: 'Órbita azul',
    type: 'movie',
    thumbnailUrl: 'assets/images/orbit.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Ficção', 'Aventura'],
    durationMinutes: 2,
  ),
  ContentCard(
    id: 'horizon',
    title: 'Além do horizonte',
    type: 'series',
    thumbnailUrl: 'assets/images/horizon.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Aventura'],
  ),
  ContentCard(
    id: 'lines',
    title: 'Entre linhas',
    type: 'doc',
    thumbnailUrl: 'assets/images/lines.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Arte'],
    durationMinutes: 2,
  ),
  ContentCard(
    id: 'city',
    title: 'Cidade de luz',
    type: 'movie',
    thumbnailUrl: 'assets/images/city.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Ficção'],
    durationMinutes: 2,
  ),
  ContentCard(
    id: 'wild',
    title: 'Mundo em movimento',
    type: 'miniseries',
    thumbnailUrl: 'assets/images/wild.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Aventura'],
  ),
  ContentCard(
    id: 'shapes',
    title: 'A forma do tempo',
    type: 'doc',
    thumbnailUrl: 'assets/images/shapes.png',
    releaseYear: 2026,
    isPremium: false,
    genres: ['Arte'],
    durationMinutes: 2,
  ),
];

class DemoCatalogSource implements SearchCatalogSource {
  @override
  String get id => 'local-demo';
  @override
  bool get supportsContentNavigation => true;
  @override
  Future<List<ContentCard>> search(String query) async {
    final terms = HomeCatalogClassification.key(query).split(RegExp(r'\s+'));
    return demoCatalog.where((card) {
      final text = HomeCatalogClassification.key(
        '${card.title} ${card.typeLabel} ${card.genres.join(' ')}',
      );
      return terms.every(text.contains);
    }).toList();
  }

  @override
  Future<List<ContentCard>> getSuggestions() async => demoCatalog;
  @override
  Future<List<ContentCard>> getPopular() async => demoCatalog;
  @override
  Future<List<ContentCard>> getRecentlyAdded() async => demoCatalog;
}

String demoDescription(ContentCard card) => switch (card.id) {
  'orbit' => 'Uma jornada visual entre órbitas, cores e novas perspectivas.',
  'horizon' => 'Três pequenas jornadas por paisagens imaginárias.',
  'lines' => 'Formas e contrastes transformam o cotidiano em arte.',
  'city' => 'A noite chega e uma cidade inventada ganha novas cores.',
  'wild' => 'Um percurso abstrato sobre ritmo e movimento.',
  _ => 'Um ensaio visual sobre as formas de perceber o tempo.',
};
