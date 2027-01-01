import 'dart:io';

import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/core/tracking/delivery_tracking_service.dart';
import 'package:deliveryflow/features/daily_orders/order_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// v27.41 stage 2 — item 3 (cancel starts/continues the return
/// trip) + item 2 semantics (cancelled shows both distances, the
/// status stays cancelled):
///
/// - Cancel is legal from BOTH live legs: 1 -> 6 (outgoing leg
///   finalized, return starts) and 2 -> 6 (ongoing return kept).
///   Arrival at the mart ends 6 -> 5 (cancelled), NEVER 3 — by
///   the «وصلت للمارت» button and by the auto-arrival geofence
///   alike (both resolve through martArrivalTargetStatus).
/// - Status 6 displays as cancelled (isCancelledLike) but is not
///   terminal, not counted and not paid: counters, the display
///   Total and the distance bonus all wait for the terminal 5,
///   even with count-returned-as-normal ON (the stored day total
///   drops at the cancel and comes back at 6 -> 5 only when the
///   setting is ON then).
/// - Illegal transitions throw: cancel from 0/3/4/5/6, finish
///   from anything but 6, direct writes 6 -> 3/1/2, return from 6.
/// - Manual km: a manually entered return km survives the finish
///   when no GPS km is passed.
/// - State 6 persists across a Hive close/reopen (app restart)
///   and recovers as the returning segment; End Order is hidden
///   while 6. Cancelled legs stay out of the average speed
///   (item 5 unchanged).
void main() {
  late Directory tmp;
  late DatabaseService db;

  const day = '2026-12-10';

  int at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 10, hour, minute).millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('df_v2741_cancel_');
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  OrderEntry entryOf(String id) =>
      db.orderRecord(day)!.entries.firstWhere((e) => e.id == id);

  /// An order driven to [status] (1 or 2) the way the tracking
  /// service leaves it, with both legs' km already recorded.
  Future<OrderEntry> liveOrder(
    int status, {
    double kmOut = 8,
    double kmBack = 7,
    double manualBonus = 0,
  }) async {
    final e = await db.addOrderEntry(
      dateKey: day,
      timestampMillis: at(10),
      createdAtMillis: at(10),
      kmOut: kmOut,
      kmBack: kmBack,
    );
    await db.updateOrderEntry(
      dateKey: day,
      entryId: e.id,
      status: status,
      manualBonusEgp: manualBonus,
      pickupTimeMillis: at(10, 5),
    );
    return entryOf(e.id);
  }

  group('transitions 1 -> 6, 2 -> 6, 6 -> 5', () {
    test('cancel from outgoing (1) finalizes the leg, lands in 6',
        () async {
      final e = await liveOrder(1, kmOut: 0, kmBack: 0);
      expect(db.orderRecord(day)!.completedOrders, 1);
      await db.markOrderCancelled(
        dateKey: day,
        entryId: e.id,
        deliveredTimeMillis: at(10, 40),
        gpsKmOut: 8.25,
        outgoingDurationSec: 2100,
        routeOutLat: const [30.0, 30.1],
        routeOutLng: const [31.0, 31.1],
      );
      final cancelled = entryOf(e.id);
      expect(cancelled.status, 6);
      expect(cancelled.isCancelledReturning, isTrue);
      expect(cancelled.isCancelledLike, isTrue);
      expect(cancelled.isCancelled, isFalse);
      expect(cancelled.isTerminal, isFalse);
      expect(cancelled.isTracking, isTrue);
      expect(cancelled.isOnReturnLeg, isTrue);
      expect(cancelled.gpsKmOut, 8.25);
      expect(cancelled.outgoingDurationSec, 2100);
      expect(cancelled.deliveredTimeMillis, at(10, 40));
      // The counted total drops at the cancel, not at the mart.
      expect(db.orderRecord(day)!.completedOrders, 0);
    });

    test('cancel from returning (2) keeps the recorded legs', () async {
      final e = await liveOrder(2);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      final cancelled = entryOf(e.id);
      expect(cancelled.status, 6);
      expect(cancelled.effectiveKmOut, 8);
      expect(cancelled.effectiveKmBack, 7);
      expect(db.orderRecord(day)!.completedOrders, 0);
    });

    test('arrival at the mart ends 6 as cancelled (5), with the '
        'finalized return leg', () async {
      final e = await liveOrder(1, kmOut: 0, kmBack: 0);
      await db.markOrderCancelled(
        dateKey: day,
        entryId: e.id,
        gpsKmOut: 8,
        outgoingDurationSec: 1800,
      );
      await db.finishCancelledReturn(
        dateKey: day,
        entryId: e.id,
        martArrivedTimeMillis: at(11, 30),
        timestampMillis: at(11, 30),
        gpsKmBack: 7.5,
        returnDurationSec: 1500,
        routeBackLat: const [30.1, 30.0],
        routeBackLng: const [31.1, 31.0],
      );
      final done = entryOf(e.id);
      expect(done.status, 5);
      expect(done.isCancelled, isTrue);
      expect(done.isTerminal, isTrue);
      expect(done.isTracking, isFalse);
      expect(done.effectiveKmTotal, 15.5);
      expect(done.martArrivedTimeMillis, at(11, 30));
      expect(db.orderRecord(day)!.completedOrders, 0);
    });

    test('manual return km survives a no-GPS finish', () async {
      final e = await liveOrder(2, kmBack: 0);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      // No GPS on the way back: the driver types the return km
      // (the detail screen's manual affordance writes kmBack).
      await db.updateOrderEntry(dateKey: day, entryId: e.id, kmBack: 6.5);
      await db.finishCancelledReturn(
        dateKey: day,
        entryId: e.id,
        martArrivedTimeMillis: at(11, 30),
        returnDurationSec: 1500,
      );
      final done = entryOf(e.id);
      expect(done.status, 5);
      expect(done.gpsKmBack, 0);
      expect(done.effectiveKmBack, 6.5);
      expect(done.isManualBack, isTrue);
      expect(done.effectiveKmTotal, 14.5);
    });

    test('pure routing helpers: cancel/mart-arrival/segment', () {
      expect(canCancelEntryStatus(1), isTrue);
      expect(canCancelEntryStatus(2), isTrue);
      for (final s in [0, 3, 4, 5, 6]) {
        expect(canCancelEntryStatus(s), isFalse, reason: 'status $s');
      }
      // Mart arrival: normal return completes, cancelled return
      // ends cancelled, everything else does not apply.
      expect(martArrivalTargetStatus(2), 3);
      expect(martArrivalTargetStatus(6), 5);
      for (final s in [0, 1, 3, 4, 5]) {
        expect(martArrivalTargetStatus(s), isNull, reason: 'status $s');
      }
      expect(segmentForEntryStatus(1), TrackingSegment.outgoing);
      expect(segmentForEntryStatus(2), TrackingSegment.returning);
      expect(segmentForEntryStatus(6), TrackingSegment.returning);
      for (final s in [0, 3, 4, 5]) {
        expect(segmentForEntryStatus(s), isNull, reason: 'status $s');
      }
    });

    test('End Order is hidden while cancelled-returning', () {
      OrderEntry withStatus(int status) => OrderEntry(
            id: 'x$status',
            dateKey: day,
            timestampMillis: at(10),
            status: status,
          );
      expect(showEndOrderButton(withStatus(1)), isTrue);
      expect(showEndOrderButton(withStatus(2)), isTrue);
      expect(showEndOrderButton(withStatus(6)), isFalse);
      expect(showEndOrderButton(withStatus(5)), isFalse);
    });
  });

  group('illegal transitions throw', () {
    test('cancel from pending/completed/returned/cancelled/6 throws',
        () async {
      final pending = await db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(9),
        createdAtMillis: at(9),
      );
      await expectLater(
        () => db.markOrderCancelled(dateKey: day, entryId: pending.id),
        throwsStateError,
      );

      final completed = await liveOrder(2);
      await db.updateOrderEntry(
          dateKey: day, entryId: completed.id, status: 3);
      await expectLater(
        () => db.markOrderCancelled(dateKey: day, entryId: completed.id),
        throwsStateError,
      );
      await db.markOrderReturned(dateKey: day, entryId: completed.id);
      await expectLater(
        () => db.markOrderCancelled(dateKey: day, entryId: completed.id),
        throwsStateError,
      );

      final cancelled = await liveOrder(2);
      await db.markOrderCancelled(dateKey: day, entryId: cancelled.id);
      // Already cancelled-returning: no second cancel.
      await expectLater(
        () => db.markOrderCancelled(dateKey: day, entryId: cancelled.id),
        throwsStateError,
      );
      await db.finishCancelledReturn(dateKey: day, entryId: cancelled.id);
      await expectLater(
        () => db.markOrderCancelled(dateKey: day, entryId: cancelled.id),
        throwsStateError,
      );
    });

    test('finish from anything but 6 throws; 6 never completes',
        () async {
      final live = await liveOrder(2);
      await expectLater(
        () => db.finishCancelledReturn(dateKey: day, entryId: live.id),
        throwsStateError,
      );

      await db.markOrderCancelled(dateKey: day, entryId: live.id);
      // No direct write out of 6 — above all not 6 -> 3.
      for (final target in [0, 1, 2, 3]) {
        await expectLater(
          () => db.updateOrderEntry(
              dateKey: day, entryId: live.id, status: target),
          throwsStateError,
          reason: '6 -> $target must be blocked',
        );
      }
      // Nor can it be "returned" instead of finishing cancelled.
      await expectLater(
        () => db.markOrderReturned(dateKey: day, entryId: live.id),
        throwsStateError,
      );
      expect(entryOf(live.id).status, 6);

      await db.finishCancelledReturn(dateKey: day, entryId: live.id);
      expect(entryOf(live.id).status, 5);
      // Terminal: no second finish, no revival.
      await expectLater(
        () => db.finishCancelledReturn(dateKey: day, entryId: live.id),
        throwsStateError,
      );
      await expectLater(
        () => db.updateOrderEntry(
            dateKey: day, entryId: live.id, status: 3),
        throwsStateError,
      );
    });
  });

  group('counters exclude 6 until terminal', () {
    test('tallies + weekly totals: 6 is in-progress, then cancelled',
        () async {
      final e = await liveOrder(2);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);

      var tallies = daySummaryTallies(db.orderRecord(day));
      expect(tallies.completed, 0);
      expect(tallies.inProgress, 1);
      expect(tallies.cancelled, 0);
      expect(tallies.totalAll, 0);
      expect(tallies.total, 1);

      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 0);
      expect(report.totalOrdersAll, 0);

      await db.finishCancelledReturn(dateKey: day, entryId: e.id);
      tallies = daySummaryTallies(db.orderRecord(day));
      expect(tallies.completed, 0);
      expect(tallies.inProgress, 0);
      expect(tallies.cancelled, 1);
      expect(tallies.totalAll, 1);

      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 0);
      expect(report.totalOrdersAll, 1);
    });

    test('setting ON: total still drops at 6, returns at 5', () async {
      await db.setCountReturnedAsNormal(true);
      final e = await liveOrder(2, manualBonus: 7);
      expect(db.orderRecord(day)!.completedOrders, 1);

      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      // Terminal-only even with the setting ON.
      expect(db.orderRecord(day)!.completedOrders, 0);
      expect(countsForPay(entryOf(e.id), true), isFalse);

      await db.finishCancelledReturn(dateKey: day, entryId: e.id);
      expect(db.orderRecord(day)!.completedOrders, 1);
      expect(countsForPay(entryOf(e.id), true), isTrue);
    });

    test('toggling the setting while 6 does not move the total',
        () async {
      final e = await liveOrder(2);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      expect(db.orderRecord(day)!.completedOrders, 0);

      await db.setCountReturnedAsNormal(true);
      expect(db.orderRecord(day)!.completedOrders, 0);

      // Finishing with the setting ON restores the count.
      await db.finishCancelledReturn(dateKey: day, entryId: e.id);
      expect(db.orderRecord(day)!.completedOrders, 1);

      await db.setCountReturnedAsNormal(false);
      expect(db.orderRecord(day)!.completedOrders, 0);
    });

    test('deleting a cancelled-returning order drops nothing',
        () async {
      final e = await liveOrder(2);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      expect(db.orderRecord(day)!.completedOrders, 0);
      await db.deleteOrderEntry(dateKey: day, entryId: e.id);
      expect(db.orderRecord(day)!.completedOrders, 0);
      expect(db.orderRecord(day)!.entries, isEmpty);
    });
  });

  group('bonus waits for the terminal cancelled state', () {
    Future<void> enableAllPay() async {
      final s = db.settings
        ..perOrderPricingEnabled = true
        ..applyDistanceToggle(true, 0)
        ..applyFlatBonus(10, 0);
      await db.saveSettings(s);
    }

    test('distance bonus: 0 at 6, earned at 5 (15 km => 10 EGP)',
        () async {
      await enableAllPay();
      final e = await liveOrder(2, manualBonus: 7);
      await db.markOrderCancelled(dateKey: day, entryId: e.id);

      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalDistanceBonus, 0);
      expect(report.totalFlatBonus, 0);
      expect(report.totalManualBonus, 0);
      expect(report.totalOrderEarnings, 0);
      expect(report.totalOrders, 0);

      await db.finishCancelledReturn(dateKey: day, entryId: e.id);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      // Distance bonus always (item 1); flat/manual/price stay
      // gated behind count-returned-as-normal (OFF here).
      expect(report.totalDistanceBonus, 10);
      expect(report.totalFlatBonus, 0);
      expect(report.totalManualBonus, 0);
      expect(report.totalOrderEarnings, 0);

      await db.setCountReturnedAsNormal(true);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalDistanceBonus, 10);
      expect(report.totalFlatBonus, 10);
      expect(report.totalManualBonus, 7);
      expect(report.totalOrderEarnings, 61);
      expect(report.totalOrders, 1);
    });

    test('cancelled legs stay out of the average speed (item 5)',
        () async {
      // A cancelled order with full GPS legs must not feed the
      // personal average speed, at 6 or at 5.
      final e = await liveOrder(2, kmOut: 0, kmBack: 0);
      await db.updateOrderEntry(
        dateKey: day,
        entryId: e.id,
        gpsKmOut: 10,
        outgoingDurationSec: 1200, // 30 km/h
        gpsKmBack: 10,
        returnDurationSec: 1200,
      );
      await db.markOrderCancelled(dateKey: day, entryId: e.id);
      expect(db.personalAvgSpeedKmh(), isNull);
      await db.finishCancelledReturn(dateKey: day, entryId: e.id);
      expect(db.personalAvgSpeedKmh(), isNull);
    });
  });

  group('persistence across restart', () {
    test('status 6 survives Hive close/reopen as returning', () async {
      final e = await liveOrder(1, kmOut: 0, kmBack: 0);
      await db.markOrderCancelled(
        dateKey: day,
        entryId: e.id,
        gpsKmOut: 8,
        outgoingDurationSec: 1800,
      );
      await Hive.close();

      final reopened = DatabaseService();
      await reopened.init(hivePath: tmp.path);
      db = reopened;
      final restored = entryOf(e.id);
      expect(restored.status, 6);
      expect(restored.isCancelledReturning, isTrue);
      expect(restored.isTracking, isTrue);
      expect(segmentForEntryStatus(restored.status),
          TrackingSegment.returning);
      expect(restored.gpsKmOut, 8);
      expect(db.orderRecord(day)!.completedOrders, 0);

      // And it can still finish as cancelled after the restart.
      await db.finishCancelledReturn(
        dateKey: day,
        entryId: e.id,
        gpsKmBack: 7,
        returnDurationSec: 1500,
      );
      expect(entryOf(e.id).status, 5);
      expect(entryOf(e.id).effectiveKmTotal, 15);
    });
  });
}
