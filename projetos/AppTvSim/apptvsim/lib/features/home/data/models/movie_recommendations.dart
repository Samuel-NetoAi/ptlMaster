import 'content_recommendations.dart';

/// Compatibility for callers that only request movie recommendations.
class MovieRecommendations extends ContentRecommendations {
  MovieRecommendations(super.current, super.catalog);
}
