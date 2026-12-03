import 'progress_entry.dart';

class ProgressHistoryFailure implements Exception {
  const ProgressHistoryFailure(this.cachedEntries);
  final List<ProgressEntry> cachedEntries;
}
