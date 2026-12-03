import 'package:apptvsim/features/home/domain/live_schedule.dart';
import 'package:apptvsim/features/home/domain/live_schedule_source.dart';

LiveSchedule liveScheduleFixture({
  int dayOfWeek = 4,
  String image = 'asset:assets/images/partners/aurora/poster-rhythm.webp',
}) {
  return LiveSchedule([
    LiveScheduleBlock(
      id: 'morning',
      type: LiveScheduleBlockType.content,
      dayOfWeek: dayOfWeek,
      startSeconds: 8 * 3600,
      endSeconds: 12 * 3600,
      content: LiveScheduleContent(
        id: 'content-morning',
        title: 'Manhã Sim',
        type: 'movie',
        thumbnailUrl: image,
      ),
    ),
    LiveScheduleBlock(
      id: 'afternoon',
      type: LiveScheduleBlockType.content,
      dayOfWeek: dayOfWeek,
      startSeconds: 12 * 3600,
      endSeconds: 16 * 3600,
      content: LiveScheduleContent(
        id: 'content-afternoon',
        title: 'TV Sim Notícias — Tarde',
        type: 'doc',
        thumbnailUrl: image,
      ),
    ),
    LiveScheduleBlock(
      id: 'commercial',
      type: LiveScheduleBlockType.commercial,
      dayOfWeek: dayOfWeek,
      startSeconds: 16 * 3600,
      endSeconds: 16 * 3600 + 15 * 60,
    ),
    LiveScheduleBlock(
      id: 'episode',
      type: LiveScheduleBlockType.content,
      dayOfWeek: dayOfWeek,
      startSeconds: 16 * 3600 + 15 * 60,
      endSeconds: 18 * 3600,
      episode: LiveScheduleEpisode(
        id: 'episode-5',
        title: 'A grande decisão',
        number: 5,
        seriesTitle: 'Jerusa Defende',
        seasonNumber: 1,
        contentId: 'series-jerusa',
        thumbnailUrl: image,
      ),
    ),
  ]);
}

class StaticLiveScheduleSource implements LiveScheduleSource {
  StaticLiveScheduleSource(this.schedule);

  final LiveSchedule schedule;
  int calls = 0;

  @override
  Future<LiveSchedule> fetchSchedule({int? day}) async {
    calls++;
    if (day == null) return schedule;
    return LiveSchedule(schedule.forDay(day));
  }
}

class FailingLiveScheduleSource implements LiveScheduleSource {
  @override
  Future<LiveSchedule> fetchSchedule({int? day}) {
    throw Exception('offline');
  }
}
