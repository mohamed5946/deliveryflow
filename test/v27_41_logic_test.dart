import 'dart:io';

import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// v27.41 stage 1 — calculation logic only (items 1, 4, 6 core):
///
/// - Item 1: the distance bonus is paid for completed, returned AND
///   cancelled orders alike, ALWAYS — outside the
///   countReturnedAsNormal gate. Flat/manual/order-price stay
///   behind that setting exactly as in v27.40. A still-running
///   cancelled return trip (status 6, stage 2) earns nothing
///   until terminal.
/// - Item 4: the per-order price resolves against the PICKUP
///   instant (priceInstantMillis = pickup ?? creation); bonuses
///   keep resolving against creation and are never retimed.
///   OrderEntry.fromJson no longer drops createdAtMillis.
/// - Item 6 core: WeeklyReport.totalOrdersAll / DayBreakdown.
///   ordersAll / daySummaryTallies.totalAll = completed + returned
///   + cancelled + undetailed remainder, display only.
///   totalOrders (pay) semantics are untouched.
///
/// Instants are built with the local DateTime constructor so the
/// 08:00/20:00 boundary tests are timezone-robust (CI runs under
/// UTC and Africa/Cairo).
void main() {
  late Directory tmp;
  late DatabaseService db;

  const day = '2026-12-10';

  int at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 10, hour, minute).millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('df_v2741_');
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  Future<OrderEntry> completeOrder(
    int createdAt, {
    double kmOut = 0,
    double kmBack = 0,
    double manualBonus = 0,
    int? pickupAt,
  }) async {
    final e = await db.addOrderEntry(
      dateKey: day,
      timestampMillis: createdAt,
      createdAtMillis: createdAt,
      kmOut: kmOut,
      kmBack: kmBack,
    );
    await db.updateOrderEntry(
      dateKey: day,
      entryId: e.id,
      status: 3,
      manualBonusEgp: manualBonus,
      pickupTimeMillis: pickupAt,
    );
    return db.orderRecord(day)!.entries.firstWhere((x) => x.id == e.id);
  }

  Future<OrderEntry> returnedOrder(
    int createdAt, {
    double kmOut = 0,
    double kmBack = 0,
    double manualBonus = 0,
    int? pickupAt,
  }) async {
    final e = await completeOrder(createdAt,
        kmOut: kmOut,
        kmBack: kmBack,
        manualBonus: manualBonus,
        pickupAt: pickupAt);
    await db.markOrderReturned(dateKey: day, entryId: e.id);
    return db.orderRecord(day)!.entries.firstWhere((x) => x.id == e.id);
  }

  Future<OrderEntry> cancelledOrder(
    int createdAt, {
    double kmOut = 0,
    double kmBack = 0,
    double manualBonus = 0,
    int? pickupAt,
  }) async {
    final e = await db.addOrderEntry(
      dateKey: day,
      timestampMillis: createdAt,
      createdAtMillis: createdAt,
      kmOut: kmOut,
      kmBack: kmBack,
    );
    await db.updateOrderEntry(
      dateKey: day,
      entryId: e.id,
      status: 2,
      manualBonusEgp: manualBonus,
      pickupTimeMillis: pickupAt,
    );
    await db.markOrderCancelled(dateKey: day, entryId: e.id);
    await db.finishCancelledReturn(dateKey: day, entryId: e.id);
    return db.orderRecord(day)!.entries.firstWhere((x) => x.id == e.id);
  }

  /// Distance bonus on from epoch 0 (default tiers 12→5, 15→10,
  /// 20→17), flat 10 from epoch 0, per-order pricing on.
  Future<void> enableAllPay() async {
    final s = db.settings
      ..perOrderPricingEnabled = true
      ..applyDistanceToggle(true, 0)
      ..applyFlatBonus(10, 0);
    await db.saveSettings(s);
  }

  group('item 1: distance bonus always, flat/manual/price gated', () {
    test('returned and cancelled earn it equally, setting OFF and ON',
        () async {
      await enableAllPay();
      // Both drove 15 km total => tier 10 EGP each, if paid.
      await returnedOrder(at(10), kmOut: 8, kmBack: 7, manualBonus: 7);
      await cancelledOrder(at(11), kmOut: 8, kmBack: 7, manualBonus: 7);

      // Setting OFF (default): distance bonus paid anyway and
      // equally (10 + 10); everything else stays gated off.
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalDistanceBonus, 20);
      expect(report.totalOrders, 0);
      expect(report.totalFlatBonus, 0);
      expect(report.totalManualBonus, 0);
      expect(report.totalOrderEarnings, 0);
      // Salary: distance bonus alone, in both pricing modes (no
      // counted orders => no fixed pay either).
      expect(
        report.salaryTotal(
            orderPrice: 61, dailyFixedPay: 100, perOrderPricing: true),
        20,
      );
      expect(report.salaryTotal(orderPrice: 61, dailyFixedPay: 100), 20);

      // Setting ON: same distance bonus (never doubled); now the
      // gated parts count too.
      await db.setCountReturnedAsNormal(true);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalDistanceBonus, 20);
      expect(report.totalOrders, 2);
      expect(report.totalFlatBonus, 20);
      expect(report.totalManualBonus, 14);
      expect(report.totalOrderEarnings, 122); // 2 × 61, no pickup
      expect(
        report.salaryTotal(
            orderPrice: 61, dailyFixedPay: 100, perOrderPricing: true),
        122 + 20 + 20 + 14,
      );
    });

    test('completed still earns it; pending/in-progress earn nothing',
        () async {
      await enableAllPay();
      await completeOrder(at(10), kmOut: 8, kmBack: 7); // 15 km => 10
      final pending = await db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(11),
        createdAtMillis: at(11),
        kmOut: 15,
        kmBack: 15,
      );
      final inProgress = await db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(12),
        createdAtMillis: at(12),
        kmOut: 15,
        kmBack: 15,
      );
      await db.updateOrderEntry(
          dateKey: day, entryId: inProgress.id, status: 1);
      expect(pending.isTerminal, isFalse);

      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalDistanceBonus, 10);
    });

    test('status 6 (cancelled-returning) is not terminal/pay', () {
      final e = OrderEntry(
        id: 'x',
        dateKey: day,
        timestampMillis: at(10),
        status: 6,
      );
      expect(e.isTerminal, isFalse);
      expect(e.isCancelled, isFalse);
      expect(e.isCounted, isFalse);
      expect(countsForPay(e, false), isFalse);
      expect(countsForPay(e, true), isFalse);
    });
  });

  group('item 4: order price by pickup time', () {
    test('priceInstantMillis = pickup ?? creation', () {
      final withPickup = OrderEntry(
        id: 'a',
        dateKey: day,
        timestampMillis: at(21),
        createdAtMillis: at(19, 30),
        pickupTimeMillis: at(20, 30),
        status: 3,
      );
      expect(withPickup.bonusInstantMillis, at(19, 30));
      expect(withPickup.priceInstantMillis, at(20, 30));
      final noPickup = OrderEntry(
        id: 'b',
        dateKey: day,
        timestampMillis: at(21),
        createdAtMillis: at(19, 30),
        status: 3,
      );
      expect(noPickup.priceInstantMillis, at(19, 30));
      // Pre-v27.17 entry (no creation): falls back through
      // bonusInstantMillis to the stored timestamp.
      final legacy = OrderEntry(
        id: 'c',
        dateKey: day,
        timestampMillis: at(22),
        status: 3,
      );
      expect(legacy.priceInstantMillis, at(22));
    });

    test('pickup crossing 20:00 / 08:00 reprices; no pickup falls back',
        () async {
      final s = db.settings..perOrderPricingEnabled = true;
      await db.saveSettings(s);
      // Created in the day window, picked up at night => 81.
      await completeOrder(at(19, 30), pickupAt: at(20, 30));
      // Created at night, picked up in the day window => 61.
      await completeOrder(at(7, 30), pickupAt: at(8, 30));
      // No pickup recorded: creation instant prices it.
      await completeOrder(at(22)); // night => 81
      await completeOrder(at(10)); // day => 61

      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 4);
      expect(report.totalOrderEarnings, 81 + 61 + 81 + 61);
    });

    test('pickup does not retime flat/distance bonuses', () async {
      // Flat and distance both switch ON at 19:00. The order was
      // CREATED at 18:30 (before both) but picked up at 20:30:
      // price is the night price, bonuses stay at creation => 0.
      final s = db.settings
        ..perOrderPricingEnabled = true
        ..applyDistanceToggle(true, at(19))
        ..applyFlatBonus(10, at(19));
      await db.saveSettings(s);
      await completeOrder(at(18, 30),
          kmOut: 8, kmBack: 7, pickupAt: at(20, 30));

      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrderEarnings, 81);
      expect(report.totalFlatBonus, 0);
      expect(report.totalDistanceBonus, 0);
    });

    test('fromJson preserves createdAtMillis (and pickup)', () {
      final e = OrderEntry(
        id: 'x',
        dateKey: day,
        timestampMillis: at(21),
        createdAtMillis: at(19, 30),
        pickupTimeMillis: at(20, 30),
        status: 3,
      );
      final back = OrderEntry.fromJson(e.toJson());
      expect(back.createdAtMillis, at(19, 30));
      expect(back.pickupTimeMillis, at(20, 30));
      expect(back.bonusInstantMillis, at(19, 30));
      expect(back.priceInstantMillis, at(20, 30));
      // JSON written before the field existed still reads as 0.
      final oldJson = e.toJson()..remove('createdAtMillis');
      expect(OrderEntry.fromJson(oldJson).createdAtMillis, 0);
    });
  });

  group('item 6 core: totalOrdersAll vs totalOrders', () {
    test('terminal orders in Total, pending/in-progress out, pay untouched',
        () async {
      await completeOrder(at(9));
      await returnedOrder(at(10));
      await cancelledOrder(at(11));
      final inProgress = await db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(12),
        createdAtMillis: at(12),
      );
      await db.updateOrderEntry(
          dateKey: day, entryId: inProgress.id, status: 1);
      await db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(13),
        createdAtMillis: at(13),
      ); // pending

      // Setting OFF: pay count = completed + in-progress = 2;
      // display Total = completed + returned + cancelled = 3.
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 2);
      expect(report.totalOrdersAll, 3);
      final breakdown = report.days.firstWhere((d) => d.dateKey == day);
      expect(breakdown.orders, 2);
      expect(breakdown.ordersAll, 3);
      final tallies = daySummaryTallies(db.orderRecord(day));
      expect(tallies.totalAll, 3);
      expect(tallies.total, 5); // every entry, as before

      // Setting ON moves returned/cancelled into the pay count;
      // the display Total does not move.
      await db.setCountReturnedAsNormal(true);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 4);
      expect(report.totalOrdersAll, 3);
    });

    test('undetailed remainder is included in Total', () async {
      // Legacy bulk day: 5 counted orders, no entries at all.
      await db.upsertOrderRecord(dateKey: day, completedOrders: 5);
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 5);
      expect(report.totalOrdersAll, 5);

      // A returned entry on top of the bulk day (setting OFF):
      // pay stays 5, Total becomes 5 undetailed + 1 returned.
      await returnedOrder(at(10));
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 5);
      expect(report.totalOrdersAll, 6);
      expect(daySummaryTallies(db.orderRecord(day)).totalAll, 6);
    });

    test('count-only orders are terminal and in both totals', () async {
      await db.addCountOnlyEntries(
        dateKey: day,
        count: 3,
        timestampMillis: at(10),
        createdAtMillis: at(10),
      );
      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 3);
      expect(report.totalOrdersAll, 3);
    });
  });
}
