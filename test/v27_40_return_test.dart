import 'dart:io';

import 'package:deliveryflow/core/cloud/cloud_types.dart';
import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:deliveryflow/theme/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// v27.40: order return + cancel, per-order time pricing, and the
/// removal of the v27.24 liquid-glass trial.
///
/// - Delivered -> returned (status 3 -> 4) is the only way to reach
///   returned; cancel (v27.41) goes 1/2 -> 6 (cancelled-returning)
///   -> 5 at the mart. A direct status write to 4/5/6 throws.
///   (The cancel transitions themselves are covered in depth in
///   v27_41_cancel_return_test.dart; here cancelled orders are
///   driven through both steps to the terminal state.)
/// - Returned/cancelled count in returns like cancelled: NOT in the
///   delivered count and NOT in salary/pay — unless the
///   count-returned-as-normal setting is ON.
/// - Their driven distance still counts in the day totals, exactly
///   like a normal order's (out and back).
/// - Per-order pricing prices each order by its own instant
///   (08:00–20:00 = 61 EGP, 20:00–08:00 = 81 EGP by default); there
///   is no daily fixed pay in that mode, and bonuses still apply on
///   top in both modes. (v27.41: that instant is the PICKUP time
///   with creation as fallback — these tests record no pickup, so
///   the creation fallback prices them exactly as before; pickup
///   pricing itself is covered in v27_41_logic_test.dart.)
/// - Price tests build instants with the local DateTime constructor
///   so they are timezone-robust: CI runs the suite under UTC and
///   Africa/Cairo, and 10:00 local is 10:00 local in both.
void main() {
  late Directory tmp;
  late DatabaseService db;

  /// Local instant for a time of day on the fixed test day.
  int at(int hour, [int minute = 0]) =>
      DateTime(2026, 12, 10, hour, minute).millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('df_v2740_');
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  Future<OrderEntry> startOrder(String dateKey, int createdAt) async {
    final e = await db.addOrderEntry(
      dateKey: dateKey,
      timestampMillis: createdAt,
      createdAtMillis: createdAt,
    );
    return e;
  }

  Future<OrderEntry> completeOrder(String dateKey, int createdAt,
      {double kmOut = 0, double kmBack = 0, double manualBonus = 0}) async {
    final e = await db.addOrderEntry(
      dateKey: dateKey,
      timestampMillis: createdAt,
      createdAtMillis: createdAt,
      kmOut: kmOut,
      kmBack: kmBack,
    );
    await db.updateOrderEntry(
      dateKey: dateKey,
      entryId: e.id,
      status: 3,
      manualBonusEgp: manualBonus,
    );
    return db.orderRecord(dateKey)!.entries.firstWhere((x) => x.id == e.id);
  }

  group('return / cancel transitions', () {
    test('completed -> returned drops the day total (setting OFF)', () async {
      final e = await completeOrder('2026-12-10', at(10));
      expect(db.orderRecord('2026-12-10')!.completedOrders, 1);
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: e.id);
      final rec = db.orderRecord('2026-12-10')!;
      expect(rec.entries.single.status, 4);
      expect(rec.entries.single.isReturned, isTrue);
      expect(rec.completedOrders, 0);
    });

    test('arrived at customer -> cancelled drops the day total', () async {
      final e = await startOrder('2026-12-10', at(10));
      await db.updateOrderEntry(
          dateKey: '2026-12-10', entryId: e.id, status: 2);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 1);
      // v27.41: cancel lands in cancelled-returning (6) first —
      // the day total drops at the cancel, not at the mart.
      await db.markOrderCancelled(dateKey: '2026-12-10', entryId: e.id);
      var rec = db.orderRecord('2026-12-10')!;
      expect(rec.entries.single.status, 6);
      expect(rec.entries.single.isCancelledReturning, isTrue);
      expect(rec.completedOrders, 0);
      await db.finishCancelledReturn(
          dateKey: '2026-12-10', entryId: e.id);
      rec = db.orderRecord('2026-12-10')!;
      expect(rec.entries.single.status, 5);
      expect(rec.entries.single.isCancelled, isTrue);
      expect(rec.completedOrders, 0);
    });

    test('return from a non-completed order throws', () async {
      final pending = await startOrder('2026-12-10', at(10));
      await expectLater(
        () => db.markOrderReturned(
            dateKey: '2026-12-10', entryId: pending.id),
        throwsStateError,
      );
      final completed = await completeOrder('2026-12-10', at(11));
      await expectLater(
        () => db.markOrderCancelled(
            dateKey: '2026-12-10', entryId: completed.id),
        throwsStateError,
      );
    });

    test('direct status write to 4/5/6 throws', () async {
      final e = await completeOrder('2026-12-10', at(10));
      await expectLater(
        () => db.updateOrderEntry(
            dateKey: '2026-12-10', entryId: e.id, status: 4),
        throwsArgumentError,
      );
      await expectLater(
        () => db.updateOrderEntry(
            dateKey: '2026-12-10', entryId: e.id, status: 5),
        throwsArgumentError,
      );
      await expectLater(
        () => db.updateOrderEntry(
            dateKey: '2026-12-10', entryId: e.id, status: 6),
        throwsArgumentError,
      );
    });

    test('deleting a returned order does not drop the total twice',
        () async {
      final e = await completeOrder('2026-12-10', at(10));
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: e.id);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 0);
      await db.deleteOrderEntry(dateKey: '2026-12-10', entryId: e.id);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 0);
    });

    test('setting ON: return keeps the total; delete then drops it',
        () async {
      final s = db.settings..countReturnedAsNormal = true;
      await db.saveSettings(s);
      final e = await completeOrder('2026-12-10', at(10));
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: e.id);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 1);
      await db.deleteOrderEntry(dateKey: '2026-12-10', entryId: e.id);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 0);
    });

    test('toggling the setting re-balances stored day totals', () async {
      final e = await completeOrder('2026-12-10', at(10));
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: e.id);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 0);
      await db.setCountReturnedAsNormal(true);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 1);
      await db.setCountReturnedAsNormal(false);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 0);
    });
  });

  group('counting and tallies', () {
    test('tallies split returned/cancelled out of completed', () async {
      const day = '2026-12-10';
      await completeOrder(day, at(9));
      final ret = await completeOrder(day, at(10));
      await db.markOrderReturned(dateKey: day, entryId: ret.id);
      final can = await startOrder(day, at(11));
      await db.updateOrderEntry(dateKey: day, entryId: can.id, status: 2);
      await db.markOrderCancelled(dateKey: day, entryId: can.id);
      await db.finishCancelledReturn(dateKey: day, entryId: can.id);
      final prog = await startOrder(day, at(12));
      await db.updateOrderEntry(dateKey: day, entryId: prog.id, status: 1);
      await startOrder(day, at(13)); // pending
      final tallies =
          daySummaryTallies(db.orderRecord(day));
      expect(tallies.completed, 1);
      expect(tallies.inProgress, 1);
      expect(tallies.pending, 1);
      expect(tallies.returned, 1);
      expect(tallies.cancelled, 1);
      expect(tallies.total, 5);
      expect(db.orderRecord(day)!.completedOrders, 2);
    });

    test('countsForPay follows the setting', () {
      final e = OrderEntry(
        id: 'x',
        dateKey: '2026-12-10',
        timestampMillis: at(10),
        status: 4,
      );
      expect(countsForPay(e, false), isFalse);
      expect(countsForPay(e, true), isTrue);
      final c = OrderEntry(
        id: 'y',
        dateKey: '2026-12-10',
        timestampMillis: at(10),
        status: 5,
      );
      expect(countsForPay(c, false), isFalse);
      expect(countsForPay(c, true), isTrue);
    });
  });

  group('distance counts for returned/cancelled like a normal order', () {
    test('returned and cancelled km stay in the day totals', () async {
      const day = '2026-12-10';
      final ret = await completeOrder(day, at(10), kmOut: 3, kmBack: 2);
      await db.markOrderReturned(dateKey: day, entryId: ret.id);
      final can = await startOrder(day, at(11));
      await db.updateOrderEntry(
        dateKey: day,
        entryId: can.id,
        status: 2,
        kmOut: 4,
        kmBack: 1,
      );
      await db.markOrderCancelled(dateKey: day, entryId: can.id);
      await db.finishCancelledReturn(dateKey: day, entryId: can.id);
      final rec = db.orderRecord(day)!;
      expect(rec.totalKmOut, 7);
      expect(rec.totalKmBack, 3);
      expect(rec.totalKm, 10);
    });
  });

  group('per-order time pricing', () {
    test('defaults are 08:00-20:00 = 61, 20:00-08:00 = 81', () {
      final periods = defaultOrderPricePeriods();
      expect(periods.length, 2);
      expect(periods[0].startMinutes, 8 * 60);
      expect(periods[0].endMinutes, 20 * 60);
      expect(periods[0].priceEgp, 61);
      expect(periods[1].startMinutes, 20 * 60);
      expect(periods[1].endMinutes, 8 * 60);
      expect(periods[1].priceEgp, 81);
    });

    test('resolveOrderPriceAt follows the instant it is given', () {
      final periods = defaultOrderPricePeriods();
      expect(resolveOrderPriceAt(periods, at(10)), 61);
      expect(resolveOrderPriceAt(periods, at(19, 59)), 61);
      expect(resolveOrderPriceAt(periods, at(8)), 61);
      expect(resolveOrderPriceAt(periods, at(20)), 81);
      expect(resolveOrderPriceAt(periods, at(22)), 81);
      expect(resolveOrderPriceAt(periods, at(3)), 81);
      expect(resolveOrderPriceAt(periods, at(7, 59)), 81);
    });

    test('coversMinutes wraps past midnight; end is exclusive', () {
      const night = OrderPricePeriod(
          startMinutes: 20 * 60, endMinutes: 8 * 60, priceEgp: 81);
      expect(night.coversMinutes(23 * 60), isTrue);
      expect(night.coversMinutes(2 * 60), isTrue);
      expect(night.coversMinutes(12 * 60), isFalse);
      expect(night.coversMinutes(20 * 60), isTrue);
      expect(night.coversMinutes(8 * 60), isFalse);
      const day = OrderPricePeriod(
          startMinutes: 8 * 60, endMinutes: 20 * 60, priceEgp: 61);
      expect(day.coversMinutes(8 * 60), isTrue);
      expect(day.coversMinutes(20 * 60), isFalse);
      const empty = OrderPricePeriod(
          startMinutes: 8 * 60, endMinutes: 8 * 60, priceEgp: 61);
      expect(empty.coversMinutes(8 * 60), isFalse);
    });

    test('overlap detection incl. midnight wrap', () {
      const day = OrderPricePeriod(
          startMinutes: 8 * 60, endMinutes: 20 * 60, priceEgp: 61);
      const night = OrderPricePeriod(
          startMinutes: 20 * 60, endMinutes: 8 * 60, priceEgp: 81);
      const evening = OrderPricePeriod(
          startMinutes: 19 * 60, endMinutes: 21 * 60, priceEgp: 70);
      const early = OrderPricePeriod(
          startMinutes: 2 * 60, endMinutes: 4 * 60, priceEgp: 70);
      expect(orderPricePeriodsOverlap(day, night), isFalse);
      expect(orderPricePeriodsOverlap(day, evening), isTrue);
      expect(orderPricePeriodsOverlap(night, early), isTrue);
      expect(orderPricePeriodsOverlap(day, early), isFalse);
      expect(
        orderPricePeriodOverlapsOthers([day, night], evening),
        isTrue,
      );
      expect(
        orderPricePeriodOverlapsOthers([day, night], day, ignoreIndex: 0),
        isFalse,
      );
    });

    test('encode/decode round-trip', () {
      final periods = defaultOrderPricePeriods();
      expect(decodeOrderPricePeriods(encodeOrderPricePeriods(periods)).length,
          2);
      expect(decodeOrderPricePeriods(''), isEmpty);
      expect(decodeOrderPricePeriods('not json'), isEmpty);
    });

    test('settings default to Mohamed’s windows; orderPriceAt resolves',
        () {
      final s = UserSettings();
      expect(s.orderPricePeriods.length, 2);
      expect(s.orderPriceAt(at(10)), 61);
      expect(s.orderPriceAt(at(22)), 81);
    });

    test('settings JSON + Hive round-trip keeps the new fields', () async {
      final s = UserSettings()
        ..perOrderPricingEnabled = true
        ..countReturnedAsNormal = true
        ..orderPricePeriods = [
          const OrderPricePeriod(
              startMinutes: 0, endMinutes: 12 * 60, priceEgp: 50),
          const OrderPricePeriod(
              startMinutes: 12 * 60, endMinutes: 0, priceEgp: 90),
        ];
      final back = UserSettings.fromJson(s.toJson());
      expect(back.perOrderPricingEnabled, isTrue);
      expect(back.countReturnedAsNormal, isTrue);
      expect(back.orderPricePeriods.length, 2);
      expect(back.orderPricePeriods[1].priceEgp, 90);
      await db.saveSettings(s);
      final stored = db.settings;
      expect(stored.perOrderPricingEnabled, isTrue);
      expect(stored.countReturnedAsNormal, isTrue);
      expect(stored.orderPricePeriods.length, 2);
      expect(stored.orderPriceAt(at(14)), 90);
    });
  });

  group('salary in per-order mode', () {
    Future<void> enablePerOrderPricing() async {
      final s = db.settings
        ..orderPrice = 61
        ..dailyFixedPay = 100
        ..perOrderPricingEnabled = true;
      await db.saveSettings(s);
    }

    test('orders price by their own instant (creation fallback, '
        'no pickup recorded); no daily fixed pay', () async {
      await enablePerOrderPricing();
      await completeOrder('2026-12-10', at(10));
      await completeOrder('2026-12-10', at(22));
      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 2);
      expect(report.totalOrderEarnings, 142);
      expect(
        report.salaryTotal(
            orderPrice: 61, dailyFixedPay: 100, perOrderPricing: true),
        142,
      );
      // Fixed mode on the same data still uses the old formula.
      expect(
        report.salaryTotal(orderPrice: 61, dailyFixedPay: 100),
        2 * 61 + 100,
      );
    });

    test('manual + flat bonuses apply on top in BOTH modes', () async {
      await enablePerOrderPricing();
      await completeOrder('2026-12-10', at(10), manualBonus: 5);
      await completeOrder('2026-12-10', at(22));
      final s = db.settings..applyFlatBonus(10, 0);
      await db.saveSettings(s);
      final report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalFlatBonus, 20);
      expect(report.totalManualBonus, 5);
      expect(
        report.salaryTotal(
            orderPrice: 61, dailyFixedPay: 100, perOrderPricing: true),
        142 + 20 + 5,
      );
      expect(
        report.salaryTotal(orderPrice: 61, dailyFixedPay: 100),
        2 * 61 + 100 + 20 + 5,
      );
    });

    test('returned order earns nothing by default, earns when counted',
        () async {
      await enablePerOrderPricing();
      final e = await completeOrder('2026-12-10', at(10));
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: e.id);
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 0);
      expect(report.totalOrderEarnings, 0);
      expect(
        report.salaryTotal(
            orderPrice: 61, dailyFixedPay: 100, perOrderPricing: true),
        0,
      );
      await db.setCountReturnedAsNormal(true);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 1);
      expect(report.totalOrderEarnings, 61);
    });
  });

  group('cloud day salary with order earnings', () {
    test('orderEarnings replaces fixed price + fixed pay', () {
      expect(
        computeDaySalary(
          ordersCount: 2,
          orderPrice: 61,
          dailyFixedPay: 100,
          distanceBonus: 5,
          manualBonus: 0,
          flatBonus: 0,
          orderEarnings: 142,
        ),
        147,
      );
      expect(
        computeDaySalary(
          ordersCount: 2,
          orderPrice: 61,
          dailyFixedPay: 100,
          distanceBonus: 5,
          manualBonus: 0,
          flatBonus: 0,
        ),
        2 * 61 + 100 + 5,
      );
    });

    test('buildDaySummary stores the earnings in the breakdown', () {
      final summary = buildDaySummary(
        uid: 'u1',
        dateKey: '2026-12-10',
        ordersCount: 2,
        totalKm: 10,
        orderPrice: 0,
        dailyFixedPay: 0,
        distanceBonus: 0,
        manualBonus: 0,
        flatBonus: 0,
        orderEarnings: 142,
      );
      expect(summary.salaryTotal, 142);
      expect(summary.orderEarnings, 142);
      expect(summary.hasBreakdown, isTrue);
      final back = CloudDaySummary.fromJson('u1', summary.toJson());
      expect(back.orderEarnings, 142);
      expect(back.salaryTotal, 142);
    });
  });

  group('v27.24 liquid trial is fully removed', () {
    test('no liquid opt-in or setting survives in lib/ or l10n', () {
      final libDir = Directory('lib');
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final src = entity.readAsStringSync();
        expect(src, isNot(contains('liquidGlassEnabled')),
            reason: '${entity.path} still references the removed setting');
        expect(src, isNot(contains('liquid:')),
            reason: '${entity.path} still opts into liquid glass');
      }
      for (final path in ['lib/l10n/app_en.arb', 'lib/l10n/app_ar.arb']) {
        final arb = File(path).readAsStringSync();
        expect(arb, isNot(contains('"liquidGlass"')),
            reason: '$path still defines the removed key');
      }
    });
  });

  group('GlassButton compact + custom gradient (return button)', () {
    testWidgets('two compact buttons fit a 360dp row; return tap fires',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      var returned = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: GlassButton(
                      compact: true,
                      label: 'View details',
                      icon: Icons.keyboard_arrow_down_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      compact: true,
                      label: 'Return order',
                      icon: Icons.undo_rounded,
                      gradientColors: const [
                        Color(0xFFFFD54F),
                        Color(0xFFFFB300),
                      ],
                      foregroundColor: Colors.black87,
                      onPressed: () => returned = true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Return order'));
      await tester.pumpAndSettle();
      expect(returned, isTrue);
    });
  });
}
