// v27.33 — Management dashboard logic (pure functions, no widgets).
//
// Every number on the dashboard derives from daily summary docs only
// (one small doc per driver per day), so a ~30-driver team costs the
// manager ~30 reads per day view, not thousands of raw orders.
//
// Honesty rules encoded here:
// - A driver WITHOUT a summary for the selected day is "not synced",
//   never silently shown as zero. Totals sum synced rows only.
// - A driver WITH a summary of 0 orders is synced and zero — a
//   different, visible state (zero-order alert, not sync alert).
// - The data model carries no in-progress / failed / pending order
//   state, so the dashboard never invents one: alerts cover only
//   zero orders and not-synced drivers.

import 'dart:async';

import '../../core/cloud/adjustment_logic.dart';
import '../../core/cloud/cloud_backend.dart';
import '../../core/cloud/cloud_types.dart';
import '../../core/date_time/week_calendar.dart';
import '../../core/perf/load_coalescer.dart';

/// yyyy-MM-dd for a calendar date (same format as [CloudDaySummary.dateKey]).
String managementDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// One dashboard row: a driver plus their summary for the day, if any.
class DriverDayRow {
  const DriverDayRow({required this.account, this.summary});

  final CloudAccount account;
  final CloudDaySummary? summary;

  /// Synced = a summary doc exists for the day (even with 0 orders).
  bool get synced => summary != null;

  int get orders => summary?.ordersCount ?? 0;
  double get km => summary?.totalKm ?? 0;
  double get salary => summary?.salaryTotal ?? 0;
}

/// Build rows for every user: a user without a summary for the day
/// still gets a row, flagged unsynced — never dropped.
List<DriverDayRow> buildDriverRows(
  List<CloudAccount> users,
  List<CloudDaySummary> summaries,
) {
  final byUid = {for (final s in summaries) s.uid: s};
  return [
    for (final user in users)
      DriverDayRow(account: user, summary: byUid[user.uid]),
  ];
}

/// Glanceable totals for the selected day. Sums synced rows only.
class DashboardKpis {
  const DashboardKpis({
    required this.driversActive,
    required this.totalOrders,
    required this.totalKm,
    required this.salaryDue,
  });

  final int driversActive;
  final int totalOrders;
  final double totalKm;
  final double salaryDue;
}

DashboardKpis computeKpis(List<DriverDayRow> rows) {
  var orders = 0;
  var km = 0.0;
  var salary = 0.0;
  var active = 0;
  for (final row in rows) {
    if (!row.synced) continue;
    active++;
    orders += row.orders;
    km += row.km;
    salary += row.salary;
  }
  return DashboardKpis(
    driversActive: active,
    totalOrders: orders,
    totalKm: km,
    salaryDue: salary,
  );
}

enum ManagementSort { orders, salary, name }

/// Case-insensitive name search; empty query returns all rows.
List<DriverDayRow> filterDrivers(List<DriverDayRow> rows, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return rows;
  return [
    for (final row in rows)
      if (row.account.displayName.toLowerCase().contains(q)) row,
  ];
}

/// Sort: orders desc, salary desc, or name A-Z. Ties keep name order
/// so the list never shuffles between refreshes.
List<DriverDayRow> sortDrivers(List<DriverDayRow> rows, ManagementSort sort) {
  final sorted = [...rows];
  switch (sort) {
    case ManagementSort.orders:
      sorted.sort((a, b) {
        final c = b.orders.compareTo(a.orders);
        return c != 0
            ? c
            : a.account.displayName.compareTo(b.account.displayName);
      });
    case ManagementSort.salary:
      sorted.sort((a, b) {
        final c = b.salary.compareTo(a.salary);
        return c != 0
            ? c
            : a.account.displayName.compareTo(b.account.displayName);
      });
    case ManagementSort.name:
      sorted.sort(
        (a, b) => a.account.displayName.compareTo(b.account.displayName),
      );
  }
  return sorted;
}

/// What needs attention today. No invented states: only zero orders
/// (synced) and not synced.
class DashboardAlerts {
  const DashboardAlerts({
    required this.zeroOrders,
    required this.notSynced,
  });

  final List<DriverDayRow> zeroOrders;
  final List<DriverDayRow> notSynced;

  bool get isEmpty => zeroOrders.isEmpty && notSynced.isEmpty;
}

DashboardAlerts findAlerts(List<DriverDayRow> rows) {
  return DashboardAlerts(
    zeroOrders: [
      for (final row in rows)
        if (row.synced && row.orders == 0) row,
    ],
    notSynced: [
      for (final row in rows)
        if (!row.synced) row
    ],
  );
}

/// Orders per day for a week, in [weekDateKeys] order (Sunday..Saturday).
List<int> weekOrdersPerDay(
  Map<String, List<CloudDaySummary>> weekSummaries,
  List<String> weekDateKeys,
) {
  return [
    for (final key in weekDateKeys)
      (weekSummaries[key] ?? []).fold<int>(
        0,
        (sum, s) => sum + s.ordersCount,
      ),
  ];
}

/// Per-driver week totals (orders, km, salary) from the same week data.
class DriverWeekTotals {
  const DriverWeekTotals({
    required this.orders,
    required this.km,
    required this.salary,
  });

  final int orders;
  final double km;
  final double salary;
}

Map<String, DriverWeekTotals> driverWeekTotals(
  Map<String, List<CloudDaySummary>> weekSummaries,
) {
  final orders = <String, int>{};
  final km = <String, double>{};
  final salary = <String, double>{};
  for (final day in weekSummaries.values) {
    for (final s in day) {
      orders[s.uid] = (orders[s.uid] ?? 0) + s.ordersCount;
      km[s.uid] = (km[s.uid] ?? 0) + s.totalKm;
      salary[s.uid] = (salary[s.uid] ?? 0) + s.salaryTotal;
    }
  }
  return {
    for (final uid in orders.keys)
      uid: DriverWeekTotals(
        orders: orders[uid]!,
        km: km[uid]!,
        salary: salary[uid]!,
      ),
  };
}

/// Apply a week's manager adjustments to per-driver week totals:
/// salary becomes base + bonuses − deductions for [weekKey].
/// Orders/km are untouched (adjustments are money-only).
Map<String, DriverWeekTotals> applyAdjustmentsToWeekTotals(
  Map<String, DriverWeekTotals> base,
  Map<String, List<CloudAdjustment>> adjustmentsByUid,
  String weekKey,
) {
  final out = <String, DriverWeekTotals>{};
  for (final entry in base.entries) {
    final signed = adjustmentsForWeek(
      adjustmentsByUid[entry.key] ?? const [],
      weekKey,
    ).fold<double>(0, (sum, a) => sum + a.signedAmount);
    out[entry.key] = DriverWeekTotals(
      orders: entry.value.orders,
      km: entry.value.km,
      salary: entry.value.salary + signed,
    );
  }
  return out;
}

int? lastSyncMillis(List<DriverDayRow> rows) {
  var latest = 0;
  for (final row in rows) {
    final t = row.summary?.updatedAtMillis ?? 0;
    if (t > latest) latest = t;
  }
  return latest == 0 ? null : latest;
}

/// v27.35 payouts — one driver's week money, computed the same way
/// for the Payouts row and the payout detail screen, so the two can
/// never disagree:
///   net = base + bonusAdjustments − deductionAdjustments, where
///   base = the week's day salaryTotals (which already include the
///   day-level bonuses), and the adjustments are the week's
///   weekKey-matching manager adjustments.
/// [totalBonus] is the week's full bonus picture (day-level bonus
/// components + bonus adjustments) shown on the row next to the net;
/// [deduction] is the week's deduction adjustments total. A driver
/// with no summaries but a week adjustment still gets his net
/// (unlike [driverWeekTotals], which only lists drivers that have
/// summaries).
class DriverPayoutWeek {
  const DriverPayoutWeek({
    required this.base,
    required this.dayBonus,
    required this.bonus,
    required this.deduction,
  });

  /// Sum of the week's day salaryTotals (day bonuses included).
  final double base;

  /// Sum of the week's day-level bonus components
  /// (manual + distance + flat) across the day summaries.
  final double dayBonus;

  /// Bonus adjustments for the week (weekKey match).
  final double bonus;

  /// Deduction adjustments for the week (weekKey match).
  final double deduction;

  /// Amount due: base + bonuses − deductions.
  double get net => base + bonus - deduction;

  /// Full week's bonus for the row's "+Y bonus" line.
  double get totalBonus => dayBonus + bonus;
}

DriverPayoutWeek payoutWeek({
  required Iterable<CloudDaySummary> summaries,
  required Iterable<CloudAdjustment> adjustments,
  required String weekKey,
}) {
  var base = 0.0;
  var dayBonus = 0.0;
  for (final s in summaries) {
    base += s.salaryTotal;
    dayBonus += s.manualBonus + s.distanceBonus + s.flatBonus;
  }
  var bonus = 0.0;
  var deduction = 0.0;
  for (final a in adjustmentsForWeek(adjustments.toList(), weekKey)) {
    if (a.isBonus) {
      bonus += a.amount;
    } else {
      deduction += a.amount;
    }
  }
  return DriverPayoutWeek(
    base: base,
    dayBonus: dayBonus,
    bonus: bonus,
    deduction: deduction,
  );
}

/// Everything one dashboard load fetches, already filtered to the
/// visible team (blocked drivers live only in [blocked]).
class ManagementDashboardData {
  const ManagementDashboardData({
    required this.users,
    required this.daySummaries,
    required this.weekSummaries,
    required this.weekKeys,
    required this.adjustmentsByUid,
    required this.blocked,
  });

  /// Visible team only — blocked (blacklisted) drivers are filtered
  /// out in [loadManagementDashboard], so KPIs, alerts, the week
  /// chart and the driver list never count them.
  final List<CloudAccount> users;
  final List<CloudDaySummary> daySummaries;
  final Map<String, List<CloudDaySummary>> weekSummaries;
  final List<String> weekKeys;

  /// All adjustments per driver (manager read). Week totals add the
  /// signed adjustments for the displayed week so dashboard totals
  /// stay consistent with the weekly salary rule.
  final Map<String, List<CloudAdjustment>> adjustmentsByUid;

  /// Blocked drivers (v27.35 blacklist): shown only in the Blacklist
  /// section, never in the team list, KPIs, alerts, chart or payouts.
  final List<CloudAccount> blocked;
}

/// Elite-perf: parallel dashboard load.
///
/// Before: listUsers, then each driver's day summary one by one,
/// then the week, then each driver's adjustments one by one —
/// 2N+2 SEQUENTIAL backend round trips for N drivers, so the
/// skeleton time grew linearly with team size.
/// Now: listUsers (needed to know the team), then the day
/// summaries, the week summaries and the adjustments run
/// CONCURRENTLY, each per-driver fan-out capped at [concurrency]
/// in-flight calls. Same reads, same filtering, same result —
/// only the waiting changes.
///
/// [isCurrent] is the cooperative-cancellation hook from
/// DebouncedLoader: when a newer day/refresh supersedes this load,
/// it turns false and no NEW per-driver calls are launched
/// (in-flight Firestore calls cannot be aborted; their results are
/// discarded with the stale load).
Future<ManagementDashboardData> loadManagementDashboard(
  CloudBackend backend,
  DateTime day, {
  bool Function()? isCurrent,
  int concurrency = 8,
}) async {
  bool current() => isCurrent?.call() ?? true;

  final allUsers = await backend.listUsers();
  if (!current()) throw const StaleLoadException();
  // v27.35 blacklist: blocked drivers are out of the team — their
  // rows, KPIs, alerts, week-chart contributions and payout rows
  // must all exclude them. Their data is KEPT (summaries still
  // exist server-side), so the week summaries and adjustments are
  // filtered to visible uids too, not just the user list.
  final users = allUsers.where((u) => !u.blocked).toList();
  final blocked = allUsers.where((u) => u.blocked).toList();
  final visibleUids = users.map((u) => u.uid).toSet();
  final dateKey = managementDateKey(day);
  final weekKeys = [
    for (final d in WeekCalendar.weekDays(day)) managementDateKey(d),
  ];

  // Future.wait (not record .wait): it waits for all three, then
  // throws the FIRST real error unwrapped — the UI error card and
  // the stale-load check see the actual backend error.
  final loaded = await Future.wait<Object?>([
    mapBounded<CloudAccount, CloudDaySummary?>(
      users,
      concurrency,
      (user) => backend.fetchDaySummary(user.uid, dateKey),
      shouldContinue: current,
    ),
    backend.listSummariesForDays(weekKeys),
    mapBounded<CloudAccount, List<CloudAdjustment>>(
      users,
      concurrency,
      (user) => backend.listAdjustments(user.uid),
      shouldContinue: current,
    ),
  ]);
  final dayResults = loaded[0] as List<CloudDaySummary?>;
  final rawWeek = loaded[1] as Map<String, List<CloudDaySummary>>;
  final adjustmentResults = loaded[2] as List<List<CloudAdjustment>>;

  if (!current()) throw const StaleLoadException();
  return ManagementDashboardData(
    users: users,
    daySummaries: [
      for (final s in dayResults)
        if (s != null) s
    ],
    weekSummaries: rawWeek.map(
      (key, list) => MapEntry(
        key,
        list.where((s) => visibleUids.contains(s.uid)).toList(),
      ),
    ),
    weekKeys: weekKeys,
    adjustmentsByUid: {
      for (var i = 0; i < users.length; i++) users[i].uid: adjustmentResults[i],
    },
    blocked: blocked,
  );
}
