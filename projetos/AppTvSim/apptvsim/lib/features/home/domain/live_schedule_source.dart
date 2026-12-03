import 'live_schedule.dart';

abstract interface class LiveScheduleSource {
  Future<LiveSchedule> fetchSchedule({int? day});
}
