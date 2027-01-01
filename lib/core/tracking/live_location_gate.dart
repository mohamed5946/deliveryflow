// Elite-perf trial — live-location fix gate (pure Dart, no plugins).
//
// Groundwork for separating "raw GPS stream" from "what the UI
// consumes": navigation used to run its full per-fix path (marker
// notifier, camera throttle check, deviation check) on EVERY fix
// the platform delivered. At riding speed with distanceFilter 5 m
// that is ~2 fixes/sec, and bursts can arrive faster. This gate
// coalesces bursts before they reach the UI:
//
// - The first fix is always accepted (the screen must show a
//   position as soon as one exists, even a coarse one).
// - Later fixes must be at least [minInterval] after the last
//   accepted fix AND have moved at least [minMoveM] — unless
//   [heartbeat] has elapsed, so a stationary courier still gets a
//   periodic refresh instead of a frozen marker.
// - Fixes with accuracy worse than [maxAccuracyM] (after the first)
//   and out-of-order/stale timestamps are rejected.
//
// Deliberately NOT used by the background tracking isolate: km
// accumulation there must see every step, so its existing
// accuracy/step filters stay exactly as they are. This gate is for
// display-rate consumers only.

import 'dart:math' as math;

/// One raw GPS fix, decoupled from any plugin's Position type.
class LiveFix {
  const LiveFix({
    required this.lat,
    required this.lng,
    required this.atMillis,
    this.accuracyM = 0,
  });

  final double lat;
  final double lng;

  /// Fix timestamp, epoch milliseconds.
  final int atMillis;

  /// Horizontal accuracy radius in metres (0 = unknown/perfect).
  final double accuracyM;
}

class LiveLocationGate {
  LiveLocationGate({
    this.minInterval = const Duration(milliseconds: 500),
    this.minMoveM = 3,
    this.maxAccuracyM = 50,
    this.heartbeat = const Duration(seconds: 2),
  });

  final Duration minInterval;
  final double minMoveM;
  final double maxAccuracyM;
  final Duration heartbeat;

  LiveFix? _lastAccepted;
  int _acceptedCount = 0;
  int _rejectedCount = 0;

  LiveFix? get lastAccepted => _lastAccepted;
  int get acceptedCount => _acceptedCount;
  int get rejectedCount => _rejectedCount;

  /// Returns true when [fix] should reach the UI. Accepted fixes
  /// become the new reference point; rejected ones change nothing.
  bool accept(LiveFix fix) {
    final last = _lastAccepted;
    if (last == null) {
      _lastAccepted = fix;
      _acceptedCount++;
      return true;
    }
    final elapsedMs = fix.atMillis - last.atMillis;
    final ok = elapsedMs > 0 &&
        fix.accuracyM <= maxAccuracyM &&
        elapsedMs >= minInterval.inMilliseconds &&
        (haversineM(last, fix) >= minMoveM ||
            elapsedMs >= heartbeat.inMilliseconds);
    if (ok) {
      _lastAccepted = fix;
      _acceptedCount++;
    } else {
      _rejectedCount++;
    }
    return ok;
  }

  void reset() {
    _lastAccepted = null;
    _acceptedCount = 0;
    _rejectedCount = 0;
  }

  /// Great-circle distance in metres (same formula family the
  /// platform distanceBetween uses; display gating does not need
  /// survey-grade precision).
  static double haversineM(LiveFix a, LiveFix b) {
    const earthRadiusM = 6371000.0;
    final dLat = _rad(b.lat - a.lat);
    final dLng = _rad(b.lng - a.lng);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(a.lat)) *
            math.cos(_rad(b.lat)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * earthRadiusM * math.asin(math.min(1, math.sqrt(h)));
  }

  static double _rad(double deg) => deg * math.pi / 180;
}
