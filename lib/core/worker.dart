import 'dart:async';
import 'dart:isolate';

/// The background work was stopped, ran too long, or its isolate died.
class WorkerException implements Exception {
  WorkerException(this.reason);
  final String reason; // 'cancelled' | 'timeout' | 'died'
  @override
  String toString() => 'WorkerException($reason)';
}

/// Runs a computation in its own isolate, like [Isolate.run], but can be stopped.
/// Needed because a third-party parser stuck in a loop cannot be caught any other way.
class Worker<T> {
  Worker(FutureOr<T> Function() computation, {Duration? timeout}) {
    _port.listen(_onMessage);
    if (timeout != null) _timer = Timer(timeout, () => _fail(WorkerException('timeout')));
    Isolate.spawn(_entry<T>, (_port.sendPort, computation), onExit: _port.sendPort, errorsAreFatal: true).then(
      (i) {
        _isolate = i;
        if (_done.isCompleted) i.kill(priority: Isolate.immediate);
      },
      onError: (Object e, StackTrace s) => _fail(e, s),
    );
  }

  final _port = ReceivePort();
  final _done = Completer<T>();
  Isolate? _isolate;
  Timer? _timer;

  Future<T> get result => _done.future;

  void cancel() => _fail(WorkerException('cancelled'));

  void _onMessage(Object? m) {
    if (m is (bool, Object?, String)) {
      if (m.$1) {
        if (!_done.isCompleted) _done.complete(m.$2 as T);
        _close();
      } else {
        _fail(m.$2!, StackTrace.fromString(m.$3));
      }
    } else {
      _fail(WorkerException('died')); // onExit without a result
    }
  }

  void _fail(Object e, [StackTrace? s]) {
    if (!_done.isCompleted) _done.completeError(e, s);
    _close();
  }

  void _close() {
    _timer?.cancel();
    _port.close();
    _isolate?.kill(priority: Isolate.immediate);
  }

  static Future<void> _entry<T>((SendPort, FutureOr<T> Function()) args) async {
    final (port, computation) = args;
    try {
      final value = await computation();
      Isolate.exit(port, (true, value as Object?, ''));
    } catch (e, s) {
      try {
        port.send((false, e as Object?, '$s'));
      } catch (_) {
        port.send((false, Exception('$e') as Object?, '$s')); // error object can't be sent
      }
    }
  }
}
