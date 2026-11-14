// v27.39 — live location write + old-week purge (unit tests).
//
// Live location: the driver writes his own current position to his
// profile doc (throttled: 30s + 50m) so the manager map can show
// him. Old-week purge: on app open (at most once a day) the
// signed-in driver's expired weeks' detail docs leave Firestore;
// rollups are kept (rules deny client deletes) and adjustments are
// never touched.
//
// Pure logic is tested here without a backend; the Firebase
// implementation's contract (own-doc merge-set, batch deletes
// without rollup refresh) is covered by the interface docs — there
// is no fake Firestore in this repo's dev dependencies.
import 'dart:io';

import 'package:deliveryflow/core/cloud/retention_logic.dart';
import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/core/tracking/delivery_tracking_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  group('v27.39 expiredWeekKeys', () {
    test('exactly 21 days old is NOT expired; 28+ days is', () {
      // now is a Sunday, so the weekKeys are Sundays too.
      final now = DateTime(2026, 11, 15); // Sunday
      final keys = [
        '2026-11-15', // current week
        '2026-11-08', // 7 days ago
        '2026-10-25', // exactly 21 days ago — NOT expired
        '2026-10-18', // 28 days ago — expired
        '2026-10-11', // 35 days ago — expired
      ];
      expect(expiredWeekKeys(keys, now), ['2026-10-11', '2026-10-18']);
    });

    test('empty list stays empty', () {
      expect(expiredWeekKeys([], DateTime(2026, 11, 15)), isEmpty);
    });
  });

  group('v27.39 weekDateKeys', () {
    test('seven keys, Sunday to Saturday', () {
      final keys = weekDateKeys('2026-11-08');
      expect(keys.length, 7);
      expect(keys.first, '2026-11-08');
      expect(keys.last, '2026-11-14');
    });
  });

  group('v27.39 shouldWriteLiveLocation', () {
    final base = DateTime(2026, 11, 14, 10, 0, 0);

    test('first write of a session always goes through', () {
      expect(
        shouldWriteLiveLocation(
          lastWriteAt: null,
          lastLat: null,
          lastLng: null,
          lat: 30.0,
          lng: 31.0,
          now: base,
        ),
        isTrue,
      );
    });

    test('within 30s of the last write it stays quiet', () {
      expect(
        shouldWriteLiveLocation(
          lastWriteAt: base,
          lastLat: 30.0,
          lastLng: 31.0,
          lat: 30.01,
          lng: 31.01,
          now: base.add(const Duration(seconds: 29)),
        ),
        isFalse,
      );
    });

    test('after 30s but moved less than 50m it stays quiet', () {
      expect(
        shouldWriteLiveLocation(
          lastWriteAt: base,
          lastLat: 30.0,
          lastLng: 31.0,
          lat: 30.0001, // ~11m north
          lng: 31.0,
          now: base.add(const Duration(seconds: 31)),
        ),
        isFalse,
      );
    });

    test('after 30s and moved 50m+ it writes', () {
      expect(
        shouldWriteLiveLocation(
          lastWriteAt: base,
          lastLat: 30.0,
          lastLng: 31.0,
          lat: 30.001, // ~111m north
          lng: 31.0,
          now: base.add(const Duration(seconds: 31)),
        ),
        isTrue,
      );
    });
  });

  group('v27.39 Hive marker round-trip', () {
    test('lastOldWeekPurgeMillis survives a Hive save/load cycle',
        () async {
      final tmp = await Directory.systemTemp.createTemp('df_v2739_');
      addTearDown(() async {
        await Hive.close();
        await tmp.delete(recursive: true);
      });
      final db = DatabaseService();
      await db.init(hivePath: tmp.path);
      expect(db.settings.lastOldWeekPurgeMillis, 0);
      await db.saveSettings(
        UserSettings(lastOldWeekPurgeMillis: 1792000000000),
      );
      expect(db.settings.lastOldWeekPurgeMillis, 1792000000000);
    });
  });
}
