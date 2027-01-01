// Elite-perf trial — reload coalescing primitives (pure Dart, no UI).
//
// The manager dashboard used to start a full backend load on every
// day-selector tap and then fetch each driver one after another
// (2N+2 sequential round trips for N drivers). These helpers fix
// both halves without changing what data is loaded:
//
// - [DebouncedLoader] collapses a burst of reload requests into ONE
//   load for the latest key (rapid prev/next day taps, repeated
//   refresh bumps). Callers superseded before their load starts
//   still complete — with the LATEST load's result — so no caller
//   ever sees a stale error or an unhandled async error.
// - [mapBounded] runs per-item fetches in parallel with a hard
//   concurrency cap (Firestore free-tier friendly: parallel, but
//   never an unbounded fan-out), preserving input order.
// - Cancellation is cooperative: when a newer load supersedes an
//   in-flight one, the old loader's `isCurrent()` turns false and
//   [mapBounded] stops LAUNCHING new per-item calls. Calls already
//   in flight cannot be aborted (Firestore has no cancel token) —
//   their results are simply discarded by the superseded loader.

import 'dart:async';

/// Thrown inside a superseded load to stop launching further work.
/// [DebouncedLoader] never delivers this to callers: superseded
/// callers are completed with the latest load's result instead.
class StaleLoadException implements Exception {
  const StaleLoadException();

  @override
  String toString() => 'StaleLoadException: load superseded';
}

/// Runs [task] for every item with at most [concurrency] tasks in
/// flight, preserving input order in the result.
///
/// - The first error stops launching new tasks and is rethrown after
///   in-flight tasks settle (their results are discarded).
/// - If [shouldContinue] is provided and returns false before a new
///   task would launch, launching stops and [StaleLoadException] is
///   thrown instead — this is how a superseded dashboard load stops
///   spending backend reads on a day nobody is looking at anymore.
Future<List<R>> mapBounded<T, R>(
  List<T> items,
  int concurrency,
  Future<R> Function(T item) task, {
  bool Function()? shouldContinue,
}) async {
  if (concurrency < 1) {
    throw ArgumentError.value(concurrency, 'concurrency', 'must be >= 1');
  }
  final results = List<R?>.filled(items.length, null);
  var nextIndex = 0;
  Object? firstError;
  StackTrace? firstTrace;

  Future<void> worker() async {
    while (firstError == null && nextIndex < items.length) {
      if (shouldContinue != null && !shouldContinue()) {
        firstError ??= const StaleLoadException();
        return;
      }
      final index = nextIndex++;
      try {
        results[index] = await task(items[index]);
      } catch (e, st) {
        firstError ??= e;
        firstTrace ??= st;
        return;
      }
    }
  }

  final workerCount = items.length < concurrency ? items.length : concurrency;
  await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);

  final error = firstError;
  if (error != null) {
    Error.throwWithStackTrace(error, firstTrace ?? StackTrace.current);
  }
  return [for (final r in results) r as R];
}

/// Debounces and coalesces reload requests for one screen.
///
/// Usage: call [schedule] whenever the displayed key changes (day,
/// refresh signal). The first load can pass `immediate: true` so the
/// screen does not sit empty for one debounce window on open; later
/// bursts wait [debounce] after the LAST request before loading, so
/// five rapid day taps cost one backend load, not five.
///
/// - Same key while a load for it is pending or in flight: returns
///   the same future, no duplicate backend work.
/// - New key while a load is in flight: the in-flight loader's
///   `isCurrent()` turns false immediately (cooperative cancel of
///   its remaining work) and the new load starts after [debounce].
/// - Every returned future completes with the latest load's result
///   or error — superseded callers never hang and never receive a
///   stale result.
class DebouncedLoader<T> {
  DebouncedLoader({this.debounce = const Duration(milliseconds: 300)});

  final Duration debounce;

  Timer? _timer;
  Object? _pendingKey;
  Future<T> Function(bool Function() isCurrent)? _pendingLoader;
  final List<Completer<T>> _pendingWaiters = [];

  Object? _inFlightKey;
  Future<T>? _inFlightFuture;
  int _inFlightGeneration = -1;

  /// Monotonic generation: incremented on every new-key schedule so
  /// an older in-flight loader can tell it has been superseded.
  int _generation = 0;
  bool _disposed = false;

  /// The newest scheduled load's future + generation, so waiters of
  /// a superseded load can be completed with the LATEST result even
  /// when that load already finished before the stale one settled.
  Future<T>? _latestFuture;
  int _latestGeneration = 0;

  Future<T> schedule(
    Object key,
    Future<T> Function(bool Function() isCurrent) loader, {
    bool immediate = false,
  }) {
    if (_disposed) {
      return Future.error(StateError('DebouncedLoader is disposed'));
    }
    // Coalesce: identical key already loading or queued. The
    // in-flight shortcut only applies when nothing newer is queued:
    // tapping back to the in-flight key after queueing another one
    // must queue a fresh load for it, not resurrect the stale one.
    if (key == _inFlightKey && _inFlightFuture != null && _pendingKey == null) {
      return _inFlightFuture!;
    }
    if (key == _pendingKey && _pendingWaiters.isNotEmpty) {
      return _pendingWaiters.first.future;
    }

    _generation++;
    _pendingKey = key;
    _pendingLoader = loader;
    final waiter = Completer<T>();
    _pendingWaiters.add(waiter);
    _latestFuture = waiter.future;
    _latestGeneration = _generation;

    _timer?.cancel();
    if (immediate) {
      _startPending();
    } else {
      _timer = Timer(debounce, _startPending);
    }
    return waiter.future;
  }

  void _startPending() {
    _timer?.cancel();
    _timer = null;
    final loader = _pendingLoader;
    final key = _pendingKey;
    if (loader == null || key == null) return;
    _pendingLoader = null;
    _pendingKey = null;
    final waiters = List<Completer<T>>.of(_pendingWaiters);
    _pendingWaiters.clear();

    final generation = _generation;
    bool isCurrent() => !_disposed && generation == _generation;

    // Complete [waiters] with the newest load's outcome instead of
    // this (superseded) load's stale result/error.
    void handOverToLatest() {
      final latest = _latestFuture;
      if (latest == null) return;
      latest.then(
        (value) {
          for (final w in waiters) {
            if (!w.isCompleted) w.complete(value);
          }
        },
        onError: (Object e, StackTrace st) {
          for (final w in waiters) {
            if (!w.isCompleted) w.completeError(e, st);
          }
        },
      );
    }

    bool superseded() => !_disposed && _latestGeneration > generation;

    final future = () async {
      try {
        final result = await loader(isCurrent);
        if (superseded()) {
          // Finished, but a newer load owns the screen now: never
          // deliver stale data to these waiters.
          handOverToLatest();
        } else if (!_disposed) {
          for (final w in waiters) {
            if (!w.isCompleted) w.complete(result);
          }
        }
        return result;
      } catch (e, st) {
        if (superseded()) {
          handOverToLatest();
        } else if (!_disposed) {
          for (final w in waiters) {
            if (!w.isCompleted) w.completeError(e, st);
          }
        }
        rethrow;
      } finally {
        if (_inFlightGeneration == generation) {
          _inFlightKey = null;
          _inFlightFuture = null;
          _inFlightGeneration = -1;
        }
      }
    }();

    _inFlightKey = key;
    _inFlightGeneration = generation;
    // The shared future handed to same-key callers. Its error is
    // already delivered to [waiters]; swallow it here so a load
    // nobody else awaited can never become an unhandled error.
    _inFlightFuture = future.then(
      (v) => v,
      // On error, follow the waiter: it completes with the real
      // error, or with the latest load's result when superseded.
      // Rethrowing here would create an unhandled error whenever
      // nobody took the same-key shortcut.
      onError: (Object e) =>
          waiters.isNotEmpty ? waiters.first.future : Future<T>.error(e),
    );
    // Prevent unhandled-error noise from the raw future itself.
    future.ignore();
  }

  /// Cancels any pending (not yet started) load and marks in-flight
  /// work stale. Pending waiters are dropped without completing —
  /// the owning screen is gone, so completing them (especially with
  /// an error) would only risk an unhandled async error.
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    _timer = null;
    _pendingLoader = null;
    _pendingKey = null;
    _pendingWaiters.clear();
  }
}
