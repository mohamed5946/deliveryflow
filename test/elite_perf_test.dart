// Elite-perf trial tests: reload coalescing, bounded-parallel
// dashboard load, live-location gate, and the CI/signing config
// pins that keep the trial branch from ever publishing a release.

import 'dart:io';

import 'package:deliveryflow/core/cloud/cloud_backend.dart';
import 'package:deliveryflow/core/cloud/cloud_types.dart';
import 'package:deliveryflow/core/perf/load_coalescer.dart';
import 'package:deliveryflow/core/tracking/live_location_gate.dart';
import 'package:deliveryflow/features/cloud/management_dashboard_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mapBounded', () {
    test('preserves order and caps concurrency while parallelising', () async {
      var inFlight = 0;
      var maxInFlight = 0;
      final sw = Stopwatch()..start();
      final results = await mapBounded<int, int>(
        List.generate(24, (i) => i),
        6,
        (i) async {
          inFlight++;
          if (inFlight > maxInFlight) maxInFlight = inFlight;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          inFlight--;
          return i * 2;
        },
      );
      sw.stop();
      expect(results, [for (var i = 0; i < 24; i++) i * 2]);
      expect(maxInFlight, lessThanOrEqualTo(6));
      expect(maxInFlight, greaterThan(1),
          reason: 'must actually run in parallel');
      // Sequential would take 24*20=480ms; 6-wide takes ~80ms.
      expect(sw.elapsedMilliseconds, lessThan(300));
    });

    test('first error stops launching new work', () async {
      var launched = 0;
      await expectLater(
        mapBounded<int, int>(List.generate(50, (i) => i), 4, (i) async {
          launched++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          if (i == 2) throw StateError('boom');
          return i;
        }),
        throwsStateError,
      );
      expect(launched, lessThan(50),
          reason: 'error must stop the fan-out, not run all 50');
    });

    test('shouldContinue=false stops launching (stale load)', () async {
      var launched = 0;
      var current = true;
      await expectLater(
        mapBounded<int, int>(
          List.generate(50, (i) => i),
          4,
          (i) async {
            launched++;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            if (launched >= 4) current = false;
            return i;
          },
          shouldContinue: () => current,
        ),
        throwsA(isA<StaleLoadException>()),
      );
      expect(launched, lessThan(20));
    });
  });

  group('DebouncedLoader', () {
    test('a burst of schedules runs ONE load, for the latest key', () async {
      final loader = DebouncedLoader<String>(
        debounce: const Duration(milliseconds: 30),
      );
      var runs = 0;
      Future<String> load(String key) => loader.schedule(key, (_) async {
            runs++;
            return 'data-$key';
          });
      final futures = [
        load('day1'),
        load('day2'),
        load('day3'),
        load('day4'),
        load('day5'),
      ];
      final results = await Future.wait(futures);
      expect(runs, 1, reason: 'five rapid taps = one backend load');
      expect(results, everyElement('data-day5'),
          reason: 'superseded callers get the latest result, '
              'never a stale one');
      loader.dispose();
    });

    test('same key while in flight returns the same load', () async {
      final loader = DebouncedLoader<int>(
        debounce: const Duration(milliseconds: 10),
      );
      var runs = 0;
      Future<int> task(bool Function() _) async {
        runs++;
        await Future<void>.delayed(const Duration(milliseconds: 40));
        return 7;
      }

      final a = loader.schedule('k', task, immediate: true);
      final b = loader.schedule('k', task);
      expect(await a, 7);
      expect(await b, 7);
      expect(runs, 1);
      loader.dispose();
    });

    test(
        'superseding an in-flight load hands its waiters to the new '
        'load and turns isCurrent false', () async {
      final loader = DebouncedLoader<String>(
        debounce: const Duration(milliseconds: 10),
      );
      var staleSawNotCurrent = false;
      final first = loader.schedule('old', (isCurrent) async {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        staleSawNotCurrent = !isCurrent();
        throw const StaleLoadException();
      }, immediate: true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final second = loader.schedule('new', (_) async => 'fresh');
      expect(await second, 'fresh');
      expect(await first, 'fresh',
          reason: 'stale waiter completes with the latest result, '
              'not a stale error');
      expect(staleSawNotCurrent, isTrue);
      loader.dispose();
    });

    test('immediate load does not wait out the debounce', () async {
      final loader = DebouncedLoader<int>(
        debounce: const Duration(seconds: 5),
      );
      final sw = Stopwatch()..start();
      final value = await loader.schedule('k', (_) async => 1, immediate: true);
      sw.stop();
      expect(value, 1);
      expect(sw.elapsedMilliseconds, lessThan(1000));
      loader.dispose();
    });
  });

  group('loadManagementDashboard (parallel)', () {
    test('30 drivers load in parallel batches, blocked excluded', () async {
      final backend = _SlowBackend(drivers: 30, blocked: 1);
      final sw = Stopwatch()..start();
      final data = await loadManagementDashboard(
        backend,
        DateTime(2027, 1, 4),
      );
      sw.stop();
      // Old sequential load: 1 + 29 + 1 + 29 = 60 calls x 20ms
      // = ~1200ms. Parallel (cap 8 per fan-out): listUsers 20ms +
      // ceil(29/8)=4 rounds x 20ms = ~100ms.
      expect(sw.elapsedMilliseconds, lessThan(500),
          reason: 'parallel load must beat the ~1200ms sequential '
              'baseline by a wide margin');
      expect(backend.maxInFlight, greaterThan(1));
      expect(backend.maxInFlight, lessThanOrEqualTo(17),
          reason: 'two fan-outs capped at 8 each + the week call');
      expect(data.users.length, 29);
      expect(data.blocked.length, 1);
      expect(data.daySummaries.length, 29);
      expect(data.adjustmentsByUid.length, 29);
      expect(
        data.weekSummaries.values.expand((l) => l).length,
        29,
        reason: 'blocked driver filtered out of the week too',
      );
      expect(data.weekKeys.length, 7);
    });

    test('superseded load stops launching per-driver calls', () async {
      final backend = _SlowBackend(drivers: 30, blocked: 0);
      var current = true;
      final future = loadManagementDashboard(
        backend,
        DateTime(2027, 1, 4),
        isCurrent: () => current,
      );
      // Let listUsers finish and the fan-outs start, then supersede.
      await Future<void>.delayed(const Duration(milliseconds: 35));
      current = false;
      await expectLater(future, throwsA(isA<StaleLoadException>()));
      expect(backend.perDriverCalls, lessThan(60),
          reason: 'stale load must not spend all 60 backend calls');
    });
  });

  group('LiveLocationGate', () {
    LiveFix fix(double lat, int atMs, {double acc = 5}) => LiveFix(
          lat: lat,
          lng: 31.0,
          atMillis: atMs,
          accuracyM: acc,
        );

    test('first fix always passes, bursts coalesce', () {
      final gate = LiveLocationGate();
      expect(gate.accept(fix(30.0, 0, acc: 200)), isTrue,
          reason: 'first fix shows a position even if coarse');
      // 100ms later, moved ~11m: too soon, coalesced away.
      expect(gate.accept(fix(30.0001, 100)), isFalse);
      // 600ms after accepted, moved ~11m: passes.
      expect(gate.accept(fix(30.0001, 600)), isTrue);
      expect(gate.acceptedCount, 2);
      expect(gate.rejectedCount, 1);
    });

    test('jitter, coarse and stale fixes rejected; heartbeat passes', () {
      final gate = LiveLocationGate();
      expect(gate.accept(fix(30.0, 0)), isTrue);
      // 600ms later but moved <1m: jitter.
      expect(gate.accept(fix(30.000001, 600)), isFalse);
      // Moved plenty but accuracy 80m: coarse.
      expect(gate.accept(fix(30.001, 1200, acc: 80)), isFalse);
      // Stationary heartbeat at 2s: passes so marker never freezes.
      expect(gate.accept(fix(30.0, 2000)), isTrue);
      // Out-of-order timestamp (older than last accepted).
      expect(gate.accept(fix(30.001, 1500)), isFalse);
    });
  });

  group('elite trial config pins', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final eliteCi =
        File('.github/workflows/elite-trial.yml').readAsStringSync();
    final prodCi = File('.github/workflows/build-apk.yml').readAsStringSync();

    test('release signing is fail-closed (no debug fallback)', () {
      expect(gradle, contains('fail-closed'));
      // Profile (trial) may fall back to debug only when the stable
      // trial key is absent; release signing stays fail-closed.
      expect(gradle, contains('ELITE_TRIAL_KEYSTORE_PATH'));
      expect(gradle, contains('signingConfig = if (hasReleaseKey)'));
      expect(gradle, contains('Release build refused'));
    });

    test('eliteTrial flavor: labelled, separate id, arm64 only', () {
      expect(gradle, contains('create("eliteTrial")'));
      expect(gradle, contains('applicationIdSuffix = ".elitetrial"'));
      expect(gradle, contains('DeliveryFlow ELITE TRIAL'));
      expect(eliteCi, contains('--split-per-abi'));
      expect(
        File('pubspec.yaml').readAsStringSync(),
        contains('default-flavor: prod'),
        reason: 'plain flutter run/build must keep defaulting to prod',
      );
      expect(manifest, contains(r'android:label="${appLabel}"'));
    });

    test('elite CI cannot publish: read-only, trial secret only, no release',
        () {
      expect(eliteCi,
          contains('branches: [elite-trial, elite-perf, elite-assets]'));
      expect(eliteCi, contains('contents: read'));
      expect(eliteCi, isNot(contains('contents: write')));
      // Only the stable TRIAL signing secret (install-over upgrades);
      // never production/release signing secrets.
      expect(eliteCi, contains('secrets.ELITE_TRIAL_KEYSTORE_B64'));
      expect(eliteCi, isNot(contains('KEYSTORE_B64: \${{ secrets.KEYSTORE')));
      expect(eliteCi.toLowerCase(), isNot(contains('release_keystore')));
      expect(eliteCi, isNot(contains('action-gh-release')));
      expect(eliteCi, contains('--flavor eliteTrial'));
      expect(eliteCi, contains('--dart-define=ELITE_TRIAL=true'));
      expect(eliteCi, contains('--target-platform android-arm64'));
      expect(eliteCi, contains('check_apk_size.sh'));
      expect(eliteCi, contains('check_format_changed.sh'));
      expect(eliteCi, contains('flutter analyze'));
      expect(eliteCi, contains('flutter test'));
    });

    test('production CI still publishes app-release.apk via prod flavor', () {
      expect(prodCi, contains('--flavor prod'));
      expect(prodCi, contains('app-prod-release.apk'));
      expect(prodCi, contains('app-release.apk'),
          reason: 'updater stable asset name must not change');
      expect(prodCi, contains('branches: [main]'));
    });
  });
}

/// Backend double: every call takes 20ms, so sequential vs parallel
/// load times differ by an order of magnitude and are measurable.
class _SlowBackend extends NotConfiguredBackend {
  _SlowBackend({required this.drivers, required this.blocked});

  final int drivers;
  final int blocked;
  int inFlight = 0;
  int maxInFlight = 0;
  int perDriverCalls = 0;

  static const _delay = Duration(milliseconds: 20);

  Future<T> _slow<T>(T value, {bool perDriver = false}) async {
    if (perDriver) perDriverCalls++;
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    await Future<void>.delayed(_delay);
    inFlight--;
    return value;
  }

  List<CloudAccount> get _users => [
        for (var i = 0; i < drivers; i++)
          CloudAccount(
            uid: 'u$i',
            email: 'u$i@example.com',
            username: 'driver$i',
            blocked: i < blocked,
          ),
      ];

  @override
  Future<List<CloudAccount>> listUsers() => _slow(_users);

  @override
  Future<CloudDaySummary?> fetchDaySummary(String uid, String dateKey) => _slow(
        CloudDaySummary(
          uid: uid,
          dateKey: dateKey,
          ordersCount: 3,
          totalKm: 10,
          salaryTotal: 100,
        ),
        perDriver: true,
      );

  @override
  Future<Map<String, List<CloudDaySummary>>> listSummariesForDays(
    List<String> dateKeys,
  ) =>
      _slow({
        dateKeys.first: [
          for (final u in _users)
            CloudDaySummary(
              uid: u.uid,
              dateKey: dateKeys.first,
              ordersCount: 3,
              totalKm: 10,
              salaryTotal: 100,
            ),
        ],
      });

  @override
  Future<List<CloudAdjustment>> listAdjustments(String uid) =>
      _slow(const [], perDriver: true);
}
