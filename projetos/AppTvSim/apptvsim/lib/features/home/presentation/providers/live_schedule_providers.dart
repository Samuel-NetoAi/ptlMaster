import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/live_schedule_repository.dart';
import '../../domain/live_schedule.dart';
import '../../domain/live_schedule_source.dart';

final liveScheduleSourceProvider = Provider<LiveScheduleSource>(
  (ref) => LiveScheduleRepository.instance,
);

/// O escopo separa o cache por tenant. O header X-Canal continua sendo
/// aplicado pelo AuthInterceptor a partir do CanalStore.
final liveScheduleProvider = FutureProvider.family<LiveSchedule, String>((
  ref,
  scope,
) {
  return ref.watch(liveScheduleSourceProvider).fetchSchedule();
});
