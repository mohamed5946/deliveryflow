import 'dart:io';

import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/core/notifications/notification_service.dart';
import 'package:deliveryflow/core/providers.dart';
import 'package:deliveryflow/features/history/day_orders_screen.dart';
import 'package:deliveryflow/features/weekly_reports/past_weeks_report.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:intl/date_symbol_data_local.dart';

/// v27.41 stage 3 — items 6 (display surfaces) + 7 (lists):
///
/// - Item 7: DayOrdersScreen takes a DayOrdersFilter — all
///   (history), completed (dashboard Complete card: status 3
///   only), total (dashboard Total card: completed + returned +
///   cancelled). Pending/in-progress — including a still-running
///   cancelled return trip (6) — are in neither filtered list.
/// - Item 6 surfaces: the display Total (totalOrdersAll /
///   totalAll / ordersAll) includes returned + cancelled always,
///   and Complete excludes them (and in-progress) with the
///   countReturnedAsNormal setting ON and OFF alike — the
///   setting is pay-only. WeeklyReport.totalOrders (pay) and
///   everything it drives are untouched.
void main() {
  late Directory tmp;
  late DatabaseService db;

  const day = '2026-12-10'; // a Thursday

  int at(int hour) =>
      DateTime(2026, 12, 10, hour).millisecondsSinceEpoch;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('df_v2741_lists_');
    // PastWeeksReportBuilder formats Arabic weekday/date labels
    // with DateFormat; mirror main()'s intl initialization, as
    // the other PDF builder tests do. Without this the builder
    // throws LocaleDataException before any assertion runs.
    await initializeDateFormatting('ar');
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  Future<OrderEntry> addAt(int hour, {String notes = ''}) =>
      db.addOrderEntry(
        dateKey: day,
        timestampMillis: at(hour),
        createdAtMillis: at(hour),
        notes: notes,
      );

  Future<void> setStatus(OrderEntry e, int status) => db.updateOrderEntry(
      dateKey: day, entryId: e.id, status: status);

  /// One of every status: pending 0, to-customer 1, to-mart 2,
  /// completed 3, returned 4, cancelled 5, cancelled-returning 6.
  Future<void> seedEveryStatus() async {
    await addAt(8, notes: 'pending');
    await setStatus(await addAt(9, notes: 'to-customer'), 1);
    await setStatus(await addAt(10, notes: 'to-mart'), 2);
    await setStatus(await addAt(11, notes: 'completed'), 3);
    final returned = await addAt(12, notes: 'returned');
    await setStatus(returned, 3);
    await db.markOrderReturned(dateKey: day, entryId: returned.id);
    final cancelled = await addAt(13, notes: 'cancelled');
    await setStatus(cancelled, 2);
    await db.markOrderCancelled(dateKey: day, entryId: cancelled.id);
    await db.finishCancelledReturn(dateKey: day, entryId: cancelled.id);
    final returning = await addAt(14, notes: 'returning');
    await setStatus(returning, 2);
    await db.markOrderCancelled(dateKey: day, entryId: returning.id);
  }

  group('item 7: filterDayOrders', () {
    test('all / completed / total split by status, order kept', () {
      OrderEntry e(int status) => OrderEntry(
            id: 'e$status',
            dateKey: day,
            timestampMillis: at(8 + status),
            status: status,
          );
      final entries = [for (var s = 0; s <= 6; s++) e(s)];

      expect(
        filterDayOrders(entries, DayOrdersFilter.all)
            .map((x) => x.status),
        [0, 1, 2, 3, 4, 5, 6],
      );
      // Complete: completed only — returned/cancelled and the
      // still-running orders stay out.
      expect(
        filterDayOrders(entries, DayOrdersFilter.completed)
            .map((x) => x.status),
        [3],
      );
      // Total: the terminal orders; 6 joins only once it lands
      // as cancelled (5), exactly like the Total count.
      expect(
        filterDayOrders(entries, DayOrdersFilter.total)
            .map((x) => x.status),
        [3, 4, 5],
      );
      expect(filterDayOrders(const [], DayOrdersFilter.total), isEmpty);
    });

    test('count-only orders are completed and in both lists', () async {
      await db.addCountOnlyEntries(
        dateKey: day,
        count: 2,
        timestampMillis: at(10),
        createdAtMillis: at(10),
      );
      final entries = db.orderRecord(day)!.entries;
      expect(filterDayOrders(entries, DayOrdersFilter.completed).length, 2);
      expect(filterDayOrders(entries, DayOrdersFilter.total).length, 2);
    });
  });

  group('item 6: Complete/Total counts, setting ON and OFF', () {
    test('dashboard tallies: Complete excludes, Total includes', () async {
      await seedEveryStatus();

      // Setting OFF (default): Complete = 1 completed; Total =
      // completed + returned + cancelled = 3. In-progress (1, 2,
      // 6) and pending are in neither.
      var tallies = daySummaryTallies(db.orderRecord(day));
      expect(tallies.completed, 1);
      expect(tallies.totalAll, 3);

      // Setting ON moves returned/cancelled into PAY only — the
      // display split does not move.
      await db.setCountReturnedAsNormal(true);
      tallies = daySummaryTallies(db.orderRecord(day),
          countReturnedAsNormal: true);
      expect(tallies.completed, 1);
      expect(tallies.totalAll, 3);

      // The filtered lists agree with the card numbers.
      final entries = db.orderRecord(day)!.entries;
      expect(filterDayOrders(entries, DayOrdersFilter.completed).length,
          tallies.completed);
      expect(filterDayOrders(entries, DayOrdersFilter.total).length,
          tallies.totalAll);
    });

    test('weekly surfaces read totalOrdersAll; pay count untouched',
        () async {
      await seedEveryStatus();
      await db.upsertOrderRecord(
          dateKey: '2026-12-09', completedOrders: 4); // undetailed

      // Setting OFF: pay = in-progress (1, 2) + completed +
      // undetailed 4 = 7; display Total = 3 terminal + 4 = 7.
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 7);
      expect(report.totalOrdersAll, 7);
      final breakdown = report.days.firstWhere((d) => d.dateKey == day);
      expect(breakdown.ordersAll, 3);
      expect(
          report.days.firstWhere((d) => d.dateKey == '2026-12-09').ordersAll,
          4);
      expect(db.reportShareText(report, dayLabel: (k) => k),
          contains('Orders: 7'));

      // Setting ON: pay grows by returned + cancelled; the
      // display Total (report, share text, PDF data) does not.
      await db.setCountReturnedAsNormal(true);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 9);
      expect(report.totalOrdersAll, 7);
      expect(db.reportShareText(report, dayLabel: (k) => k),
          contains('Orders: 7'));

      final pdf = PastWeeksReportBuilder(db).build(
        locale: 'ar',
        orderPrice: 61,
        dailyFixedPay: 100,
        now: DateTime(2026, 12, 10),
      );
      expect(pdf.totalOrdersAll, 7);
      final week = pdf.weeks.single;
      expect(week.totalOrdersAll, 7);
      // Day rows sum to the week Total (display), while earnings
      // still resolve from the pay count.
      expect(week.days.fold(0, (sum, d) => sum + d.ordersAll), 7);
    });
  });

  group('item 7: DayOrdersScreen filter (widget)', () {
    Future<void> pumpDay(WidgetTester tester, DayOrdersFilter filter) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseServiceProvider.overrideWithValue(db),
            notificationServiceProvider
                .overrideWithValue(NotificationService()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: DayOrdersScreen(dateKey: day, filter: filter),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('completed list shows completed only, titled so',
        (tester) async {
      await tester.runAsync(seedEveryStatus);
      await pumpDay(tester, DayOrdersFilter.completed);
      expect(find.textContaining('الأوردرات المكتملة'), findsOneWidget);
      expect(find.text('completed'), findsOneWidget);
      expect(find.text('returned'), findsNothing);
      expect(find.text('cancelled'), findsNothing);
      expect(find.text('to-mart'), findsNothing);
    });

    testWidgets('total list shows terminal orders only', (tester) async {
      await tester.runAsync(seedEveryStatus);
      await pumpDay(tester, DayOrdersFilter.total);
      expect(find.textContaining('إجمالي الأوردرات'), findsOneWidget);
      expect(find.text('completed'), findsOneWidget);
      expect(find.text('returned'), findsOneWidget);
      expect(find.text('cancelled'), findsOneWidget);
      expect(find.text('returning'), findsNothing);
      expect(find.text('pending'), findsNothing);
    });

    testWidgets('empty filtered list says so, per filter', (tester) async {
      await tester.runAsync(() async {
        final returned = await addAt(12, notes: 'returned');
        await setStatus(returned, 3);
        await db.markOrderReturned(dateKey: day, entryId: returned.id);
      });
      await pumpDay(tester, DayOrdersFilter.completed);
      expect(find.text('لا توجد أوردرات مكتملة في هذا اليوم'),
          findsOneWidget);
    });
  });
}
