/// Optional movie enrichment. Missing values remain unknown; they are never
/// replaced with fabricated people, ratings or playback capabilities.
class MovieDetailsMetadata {
  const MovieDetailsMetadata({
    this.cast = const [],
    this.directors = const [],
    this.technicalFeatures = const [],
    this.audioLanguages = const [],
    this.subtitleLanguages = const [],
    this.review,
  });

  final List<MoviePerson> cast;
  final List<MoviePerson> directors;
  final List<String> technicalFeatures;
  final List<String> audioLanguages;
  final List<String> subtitleLanguages;
  final MovieReviewSummary? review;

  factory MovieDetailsMetadata.fromJson(Map<String, dynamic> json) {
    List<MoviePerson> people(String key) => (json[key] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MoviePerson.fromJson)
        .toList();
    List<String> strings(String key) => (json[key] as List? ?? const [])
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    return MovieDetailsMetadata(
      cast: people('cast'),
      directors: people('directors'),
      technicalFeatures: strings('technical_features'),
      audioLanguages: strings('audio_languages'),
      subtitleLanguages: strings('subtitle_languages'),
      review: json['review'] is Map<String, dynamic>
          ? MovieReviewSummary.tryFromJson(
              json['review'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class MoviePerson {
  const MoviePerson({this.name, this.portraitUrl});
  final String? name;
  final String? portraitUrl;

  factory MoviePerson.fromJson(Map<String, dynamic> json) => MoviePerson(
    name: json['name'] as String?,
    portraitUrl: json['portrait_url'] as String?,
  );
}

class MovieReviewSummary {
  const MovieReviewSummary({
    required this.score,
    required this.source,
    this.voteCount,
  }) : assert(score >= 0 && score <= 10),
       assert(voteCount == null || voteCount >= 0);
  final double score;
  final String source;
  final int? voteCount;

  static MovieReviewSummary? tryFromJson(Map<String, dynamic> json) {
    final rawScore = json['score'];
    final score = rawScore is num ? rawScore.toDouble() : null;
    final rawSource = json['source'];
    final source = rawSource is String ? rawSource.trim() : null;
    final votes = json['vote_count'];
    if (score == null ||
        !score.isFinite ||
        score < 0 ||
        score > 10 ||
        source == null ||
        source.isEmpty ||
        (votes != null && (votes is! int || votes < 0))) {
      return null;
    }
    return MovieReviewSummary(
      score: score,
      source: source,
      voteCount: votes as int?,
    );
  }
}
