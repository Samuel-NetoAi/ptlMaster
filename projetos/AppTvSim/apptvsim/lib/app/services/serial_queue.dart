import 'dart:async';
import 'dart:collection';

/// Serializa operações sem manter uma cadeia pendente após o resultado.
class SerialQueue {
  final _pending = Queue<Future<void> Function()>();
  bool _running = false;

  Future<T> run<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _pending.add(() async {
      try {
        final value = await action();
        result.complete(value);
      } catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        _running = false;
        _next();
      }
    });
    _next();
    return result.future;
  }

  void _next() {
    if (_running || _pending.isEmpty) return;
    _running = true;
    unawaited(_pending.removeFirst()());
  }
}
