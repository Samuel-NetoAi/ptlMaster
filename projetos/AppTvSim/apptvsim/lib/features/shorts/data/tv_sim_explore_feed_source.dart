import '../domain/explore_feed_source.dart';
import 'models/short_video.dart';
import 'shorts_repository.dart';

const tvSimExploreFeedSource = TvSimExploreFeedSource();

class TvSimExploreFeedSource implements ExploreFeedSource {
  const TvSimExploreFeedSource();

  @override
  String get id => 'tv-sim-brasil-shorts';

  @override
  bool get supportsComments => true;

  @override
  bool get supportsExternalShare => true;

  @override
  Future<ShortsFeedPage> getFeed({String? cursor, int perPage = 10}) {
    return ShortsRepository.instance.getFeed(cursor: cursor, perPage: perPage);
  }

  @override
  Future<ExploreLikeResult> toggleLike(String shortId) {
    return ShortsRepository.instance.toggleLike(shortId);
  }

  @override
  Future<void> registerView(String shortId) {
    return ShortsRepository.instance.registerView(shortId);
  }

  @override
  Future<void> setInterest(
    String shortId, {
    required bool interested,
    String? reason,
    String? note,
  }) => ShortsRepository.instance.setInterest(
    shortId,
    interested: interested,
    reason: reason,
    note: note,
  );

  @override
  Future<void> reportShort(String shortId, String reason) =>
      ShortsRepository.instance.reportShort(shortId, reason);

  @override
  Future<void> clearInterest(String shortId) =>
      ShortsRepository.instance.clearInterest(shortId);

  @override
  Future<void> withdrawReport(String shortId) =>
      ShortsRepository.instance.withdrawReport(shortId);
}
