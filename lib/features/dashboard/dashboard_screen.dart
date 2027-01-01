import 'dart:io';

import 'package:flutter/material.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/database/models.dart';
import '../../core/database/database_service.dart';
import '../../core/date_time/day_rollover.dart';
import '../../core/date_time/hour_blocks.dart';
import '../../core/date_time/time_format.dart';
import '../../core/logging/app_log_service.dart';
import '../../core/money_format.dart';
import '../../core/date_time/week_calendar.dart';
import '../../core/deep_link/geo_share_service.dart';
import '../../core/providers.dart';
import '../../core/tracking/delivery_tracking_service.dart';
import '../../theme/blanket_refresh.dart';
import '../../theme/design_system.dart';
import '../../theme/page_transitions.dart';
import '../../theme/pressable.dart';
import '../daily_orders/order_detail_screen.dart';
import 'day_hours_section.dart';
import '../history/day_orders_screen.dart';
import '../notifications/notifications_screen.dart';
import '../search/customer_search_screen.dart';

/// Home dashboard mirroring the approved Arabic mockup:
/// greeting header, today chips, stat cards, week-progress ring,
/// mini week strip, and a week-details CTA.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  bool _saturdayPromptShown = false;

  /// v26: "today" is mutable state — it advances automatically when the
  /// calendar day rolls over while the app stays open (see _rollover).
  DateTime _today = WeekCalendar.dateOnly(DateTime.now());

  /// Day-filter: tapping a week-strip cell selects that day and the cards
  /// above reflect it. Days with no recorded work show zero.
  late DateTime _selectedDay = DateTime(_today.year, _today.month, _today.day);

  late final DayRolloverWatcher _rollover;

  /// geo: share intake (e.g. navigation shared from the Amazon Flex
  /// driver app): checked once the home tab is ready (cold start) and
  /// on every foreground return (share while already running).
  final _geoReceiver = GeoIntentReceiver();
  bool _handlingGeo = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rollover = DayRolloverWatcher(onDayChanged: _handleDayChanged);
    _rollover.start();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkGeoIntent());
  }

  @override
  void dispose() {
    _rollover.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// v26 midnight rollover: advance "today" in place; when the selected
  /// day was the old today, follow it to the new today.
  void _handleDayChanged(DateTime previous, DateTime current) {
    if (!mounted) return;
    setState(() {
      final wasTodaySelected = WeekCalendar.isSameDay(_selectedDay, previous);
      _today = current;
      if (wasTodaySelected) _selectedDay = current;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkGeoIntent();
  }

  Future<void> _checkGeoIntent() async {
    if (_handlingGeo || !mounted) return;
    final raw = await _geoReceiver.takeNavUri();
    if (raw == null || !mounted) return;
    _handlingGeo = true;
    try {
      await handleSharedGeoUri(context, ref, raw);
    } finally {
      _handlingGeo = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final reportAsync = ref.watch(weeklyReportProvider(_today));

    final todayKey = WeekCalendar.dateKey(_today);
    final db = ref.watch(databaseServiceProvider);
    // Selected-day data for the filterable cards (defaults to today).
    final selectedKey = WeekCalendar.dateKey(_selectedDay);
    final selectedOrder = db.orderRecord(selectedKey);
    final selectedMinutes = db.recordedMinutesForDate(selectedKey);
    // v27.41 items 6/7: the cards read the display split, never
    // the stored pay total or the raw entry count. Complete =
    // completed only (returned/cancelled and still-running orders
    // excluded whatever countReturnedAsNormal says — that setting
    // is pay-only now); Total = completed + returned + cancelled
    // (+ undetailed remainder). Both match the filtered lists the
    // cards open below.
    final selectedTallies = daySummaryTallies(selectedOrder,
        countReturnedAsNormal: settings.countReturnedAsNormal);
    final selectedCompleted = selectedTallies.completed;
    final selectedTotalOrders = selectedTallies.totalAll;
    final isTodaySelected = selectedKey == todayKey;

    // Mockup greeting: fixed "مرحباً" + profile name.
    final greeting = l10n.greetingHello;
    final name = settings.displayName.isEmpty ? 'محمد' : settings.displayName;

    return Scaffold(
      backgroundColor: Colors.transparent,
      // v27.43: blanket pull-to-refresh (Mohamed's mockup) —
      // «يسطا متشدش البطانية» and rotating phrases/movements.
      body: BlanketRefresh(
        onRefresh: () async => bumpDataVersion(ref),
        child: reportAsync.when(
          loading: () => const GlassLoading(),
          error: (e, _) => Center(child: Text('$e')),
          data: (report) {
            // v26: the selected day's hours card/dialog show the report's
            // effective minutes (recorded, or auto-credited planned hours).
            var shownMinutes = selectedMinutes;
            for (final d in report.days) {
              if (d.dateKey == selectedKey) {
                shownMinutes = d.workMinutes;
                break;
              }
            }
            final hasAnyData = report.recordedDaysCount > 0 ||
                db.scheduleForWeek(_today) != null;
            final lang = settings.languageCode == 'ar' ? 'ar' : 'en';
            final selWeekday = DateFormat('EEEE', lang).format(_selectedDay);
            final selDate = DateFormat('d MMMM', lang).format(_selectedDay);
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 24 + GlassTokens.navClearanceOf(context)),
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _saturdayPrompt(context, ref, l10n),
                  _activeTrackingBanner(context, ref, l10n, todayKey, db),
                  // Greeting header: text + avatar + bell
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(greeting,
                                style: text.bodyMedium?.copyWith(
                                    color: text.bodyMedium?.color
                                        ?.withValues(alpha: 0.65))),
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800, height: 1.2),
                            ),
                          ],
                        ),
                      ),
                      Pressable(
                        onTap: () => context.go('/profile'),
                        child: _avatarContent(context, settings, name),
                      ),
                      const SizedBox(width: 10),
                      _headerIconButton(
                        context,
                        Icons.search_rounded,
                        () => Navigator.of(context).push(
                          SmoothPageRoute(
                              builder: (_) => const CustomerSearchScreen()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _headerIconButton(
                        context,
                        Icons.notifications_outlined,
                        () => Navigator.of(context).push(
                          SmoothPageRoute(
                              builder: (_) => const NotificationsScreen()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (!hasAnyData)
                    EmptyState(
                      icon: Icons.delivery_dining_rounded,
                      title: l10n.emptyStateTitle,
                      body: l10n.emptyStateBody,
                      actionLabel: l10n.emptyStateAction,
                      onAction: () => context.push('/orders?date=$todayKey'),
                    )
                  else ...[
                    // Today + completed: ONE card like the mockup — the right
                    // half shows today's completed count (tappable → today's
                    // orders list), the left half shows the date (tappable →
                    // today summary dialog).
                    GlassCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Pressable(
                              onTap: () => Navigator.of(context).push(
                                SmoothPageRoute(
                                    builder: (_) => DayOrdersScreen(
                                          dateKey: selectedKey,
                                          filter: DayOrdersFilter.completed,
                                        )),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.9),
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: LiquidPalette.primaryBlue
                                                .withValues(alpha: 0.22),
                                            blurRadius: 10,
                                            spreadRadius: -3,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                          Icons.inventory_2_rounded,
                                          color: LiquidPalette.primaryBlue,
                                          size: 20),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('$selectedCompleted',
                                              style: text.titleLarge?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      LiquidPalette.primaryBlue,
                                                  height: 1.0)),
                                          Text(l10n.completedOrdersLabel,
                                              style: text.bodySmall?.copyWith(
                                                  color: text.bodySmall?.color
                                                      ?.withValues(
                                                          alpha: 0.65))),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 44,
                            color: text.bodySmall?.color
                                    ?.withValues(alpha: 0.12) ??
                                Colors.grey.withValues(alpha: 0.2),
                          ),
                          Expanded(
                            child: Pressable(
                              onTap: () => _showDayDialog(
                                  context,
                                  l10n,
                                  selectedCompleted,
                                  shownMinutes,
                                  selectedOrder),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(isTodaySelected ? 'اليوم' : selWeekday,
                                        style: text.bodySmall?.copyWith(
                                            color: text.bodySmall?.color
                                                ?.withValues(alpha: 0.6),
                                            fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 2),
                                    Text(
                                        isTodaySelected
                                            ? '$selWeekday $selDate'
                                            : selDate,
                                        style: text.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w800),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Stat cards: total orders / work hours
                    Row(
                      children: [
                        Expanded(
                          child: _statCard(
                            context,
                            l10n.totalOrders,
                            '$selectedTotalOrders',
                            Icons.shopping_bag_rounded,
                            // v27.41 item 7: the Total card opens its
                            // own list (completed + returned +
                            // cancelled of the selected day), not
                            // the history tab.
                            onTap: () => Navigator.of(context).push(
                              SmoothPageRoute(
                                  builder: (_) => DayOrdersScreen(
                                        dateKey: selectedKey,
                                        filter: DayOrdersFilter.total,
                                      )),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statCard(
                            context,
                            l10n.weekHours,
                            WeekCalendar.formatHoursMinutes(shownMinutes),
                            Icons.schedule_rounded,
                            onTap: () =>
                                context.push('/hours?date=$selectedKey'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Week progress ring — always visible like the mockup.
                    _weekProgressCard(
                        context, l10n, report, settings.weeklyOrderGoal),
                    const SizedBox(height: 12),
                    // v27.4: this week's earnings so far — the number he
                    // actually checks daily, no trip to the report needed.
                    _earningsCard(context, l10n, report, settings),
                    const SizedBox(height: 12),
                    // Mini week strip — tapping a day filters the cards above.
                    SectionHeader(title: l10n.scheduleTitle),
                    GlassCard(
                      child: WeekDayStrip(
                        weekStart: WeekCalendar.weekStart(_today),
                        highlightedDay: _selectedDay,
                        onSelect: (day) => setState(() => _selectedDay = day),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Quick actions: add order + week details
                    SectionHeader(title: l10n.quickActions),
                    Row(
                      children: [
                        Expanded(
                          child: GlassButton(
                            label: l10n.addOrder,
                            icon: Icons.add_rounded,
                            onPressed: _addOrderNow,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GlassButton(
                            label: l10n.viewWeekDetails,
                            icon: Icons.chevron_right_rounded,
                            onPressed: () => context.go('/reports'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // v27.12: hour blocks for the selected day, full
                    // width, below Quick actions.
                    _dayHoursSection(context, db, settings),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// v27.13: hour blocks for the selected day. The section itself
  /// owns the confirmation dialogs; these callbacks only run after an
  /// explicit Yes, and every edit saves through the schedule save
  /// chokepoint ([DatabaseService.saveSchedule], which normalizes)
  /// and is logged under the schedule diagnostics category.
  /// Protected blocks are computed here (never in the widget) from
  /// the selected day's order record, excluding countOnly entries.
  Widget _dayHoursSection(
      BuildContext context, DatabaseService db, UserSettings settings) {
    final selectedKey = WeekCalendar.dateKey(_selectedDay);
    final week = db.scheduleForWeek(_selectedDay);
    DailySchedule? day;
    if (week != null) {
      for (final d in week.dailySchedules) {
        if (d.dateKey == selectedKey) day = d;
      }
    }
    final current = day;
    final record = db.orderRecord(selectedKey);
    final protected = current == null
        ? <int>{}
        : protectedBlockStarts(
            day: current, entries: record?.entries ?? const []);
    return DayHoursSection(
      day: current,
      selectedDay: _selectedDay,
      now: DateTime.now(),
      timeFormat: timeFormatModeFromStored(settings.timeFormat),
      arabic: settings.languageCode == 'ar',
      protectedBlockStarts: protected,
      onToggleBreak: (start) {
        if (current != null) {
          _saveDayHours(db, toggleBreakHour(current, start), 'toggle-break');
        }
      },
      // v27.19: true Delete — removes the hour from the day
      // completely (edge: range shrinks; middle: deleted-hour
      // record; last block: day off). Protection is enforced by
      // the widget (protected blocks cannot be swiped open).
      onDelete: (start) {
        if (current != null) {
          _saveDayHours(db, deleteHour(current, start), 'delete-hour');
        }
      },
      onAssignHour: (hour) {
        // assignHour handles no-day / day-off creation itself; the
        // save below inserts the day when the week (or the day in
        // it) does not exist yet, so Assign works from any state.
        _saveDayHours(
            db, assignHour(current, hour, selectedKey), 'assign-hour');
      },
    );
  }

  Future<void> _saveDayHours(
      DatabaseService db, DailySchedule updated, String action) async {
    final week = db.scheduleForWeek(_selectedDay);
    if (week == null) {
      // No week at all (e.g. Assign on a fresh week): create a week
      // whose only working day is the assigned one; other days are
      // day off, never invented shifts.
      final start = WeekCalendar.weekStart(_selectedDay);
      final nowMillis = DateTime.now().millisecondsSinceEpoch;
      final days = WeekCalendar.weekDays(_selectedDay)
          .map((d) => WeekCalendar.dateKey(d) == updated.dateKey
              ? updated
              : DailySchedule(
                  dateKey: WeekCalendar.dateKey(d),
                  isWorkingDay: false,
                  breakDurationMinutes: db.settings.defaultBreakDurationMinutes,
                ))
          .toList();
      await db.saveSchedule(WorkSchedule(
        id: 'sch_${WeekCalendar.dateKey(start)}',
        weekStartKey: WeekCalendar.dateKey(start),
        weekEndKey: WeekCalendar.dateKey(WeekCalendar.addDays(start, 6)),
        dailySchedules: days,
        createdAtMillis: nowMillis,
        updatedAtMillis: nowMillis,
      ));
      ref.read(appLogServiceProvider).info(
            AppLogCategory.schedule,
            'Day hours edited ($action)',
            detail: '${updated.dateKey}: (new week) -> '
                '${updated.startMinutes}-${updated.endMinutes} '
                'breaks=${updated.breakHourStarts} '
                'deleted=${updated.deletedHourStarts}',
          );
      bumpDataVersion(ref);
      if (mounted) setState(() {});
      return;
    }
    DailySchedule? old;
    for (final d in week.dailySchedules) {
      if (d.dateKey == updated.dateKey) old = d;
    }
    // Replace the day, or append it if the week somehow lacks it
    // (the save chokepoint normalizes the week afterwards).
    final days = [
      for (final d in week.dailySchedules)
        if (d.dateKey == updated.dateKey) updated else d,
      if (old == null) updated,
    ];
    await db.saveSchedule(WorkSchedule(
      id: week.id,
      weekStartKey: week.weekStartKey,
      weekEndKey: week.weekEndKey,
      dailySchedules: days,
      createdAtMillis: week.createdAtMillis,
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    ));
    ref.read(appLogServiceProvider).info(
          AppLogCategory.schedule,
          'Day hours edited ($action)',
          detail: '${updated.dateKey}: '
              '${old?.startMinutes}-${old?.endMinutes} '
              'breaks=${old?.breakHourStarts} '
              'deleted=${old?.deletedHourStarts} -> '
              '${updated.startMinutes}-${updated.endMinutes} '
              'breaks=${updated.breakHourStarts} '
              'deleted=${updated.deletedHourStarts}',
        );
    bumpDataVersion(ref);
    if (mounted) setState(() {});
  }

  Widget _headerIconButton(
      BuildContext context, IconData icon, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF262F40), Color(0xFF1A202D)]
                : const [Color(0xFFFFFFFF), Color(0xFFF6FAFF), Color(0xFFE9F0FB)],
          ),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.96),
            width: 1.2,
          ),
          boxShadow: GlassTokens.shadow(isDark),
        ),
        child: Icon(
          icon,
          color: LiquidPalette.primaryBlue,
          size: 21,
        ),
      ),
    );
  }

  Widget _statCard(
      BuildContext context, String label, String value, IconData icon,
      {VoidCallback? onTap}) {
    final text = Theme.of(context).textTheme;
    final card = GlassCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: LiquidPalette.brandGradientLg,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: LiquidPalette.primaryBlue.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: text.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.0),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(label,
                    style: text.bodySmall?.copyWith(
                        color: text.bodySmall?.color?.withValues(alpha: 0.65),
                        fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
    // Tappable cards use the Pressable dip feedback.
    if (onTap == null) return card;
    return Pressable(onTap: onTap, child: card);
  }

  /// v5.1 instant-create flow: creates a pending order immediately and
  /// opens its detail screen so GPS tracking can start.
  Future<void> _addOrderNow() async {
    final todayKey = WeekCalendar.dateKey(_today);
    final db = ref.read(databaseServiceProvider);
    final entry = await db.addOrderEntry(
      dateKey: todayKey,
      timestampMillis: DateTime.now().millisecondsSinceEpoch,
    );
    if (!mounted) return;
    bumpDataVersion(ref);
    await Navigator.of(context).push(
      SmoothPageRoute(
        builder: (_) => OrderDetailScreen(
          dateKey: todayKey,
          entryId: entry.id,
        ),
      ),
    );
  }

  Widget _weekProgressCard(BuildContext context, AppLocalizations l10n,
      WeeklyReport report, int? goal) {
    final text = Theme.of(context).textTheme;
    final g = (goal ?? 0).toDouble();
    final progress = g <= 0 ? 0.0 : (report.totalOrders / g).clamp(0.0, 1.0);
    final card = GlassCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.weekProgress,
                    style:
                        text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  goal == null
                      ? '${report.totalOrders} / –'
                      : '${report.totalOrders} / $goal',
                  style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: LiquidPalette.primaryBlue),
                ),
                if (goal == null) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.setWeeklyGoalHint,
                    style: text.bodySmall?.copyWith(
                        color: LiquidPalette.primaryBlue,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
          ProgressRing(
            progress: progress,
            size: 92,
            strokeWidth: 10,
            centerTop: '${(progress * 100).round()}%',
            centerBottom: '',
          ),
        ],
      ),
    );
    // No goal configured yet: tapping opens the profile where the
    // weekly goal can be set.
    if (goal == null) {
      return Pressable(onTap: () => context.go('/profile'), child: card);
    }
    return card;
  }

  /// v27.4: "this week's earnings so far" — the exact WeeklyReport
  /// salary model for the current week, live from the same report the
  /// dashboard already watches. v27.5: computed through the ONE
  /// shared formula ([WeeklyReport.salaryTotal] — orders, fixed pay,
  /// distance bonuses, manual bonuses; v27.6: + flat per-order
  /// bonuses). Tapping opens the weekly report. Before salary values
  /// are configured it shows the setup hint and taps through to the
  /// profile instead (zero dead buttons).
  Widget _earningsCard(BuildContext context, AppLocalizations l10n,
      WeeklyReport report, UserSettings settings) {
    final text = Theme.of(context).textTheme;
    // v27.40: per-order pricing needs no price configuration — the
    // default time windows price every order, so the card is always
    // configured in that mode. Fixed mode still needs both prices.
    final perOrderPricing = settings.perOrderPricingEnabled;
    final price = settings.orderPrice;
    final fixed = settings.dailyFixedPay;
    final configured = perOrderPricing || (price != null && fixed != null);
    final total = configured
        ? report.salaryTotal(
            orderPrice: price ?? 0,
            dailyFixedPay: fixed ?? 0,
            perOrderPricing: perOrderPricing,
          )
        : 0.0;
    return Pressable(
      onTap: () => context.go(configured ? '/reports' : '/profile'),
      child: GlassCard(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: LiquidPalette.brandGradientLg,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: LiquidPalette.primaryBlue.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(Icons.payments_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    configured ? '${formatMoney(total)} ${l10n.egpUnit}' : '–',
                    style: text.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.0),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    configured ? l10n.weekEarningsSoFar : l10n.setSalaryHint,
                    style: text.bodySmall?.copyWith(
                        color: text.bodySmall?.color?.withValues(alpha: 0.65),
                        fontWeight: FontWeight.w600),
                    maxLines: configured ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_left_rounded,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarContent(
      BuildContext context, UserSettings settings, String name) {
    final photoPath = settings.photoPath;
    final photoFile = photoPath.isNotEmpty ? File(photoPath) : null;
    final hasPhoto = photoFile != null && photoFile.existsSync();
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasPhoto ? null : LiquidPalette.brandGradientLg,
        image: hasPhoto
            ? DecorationImage(image: FileImage(photoFile), fit: BoxFit.cover)
            : null,
        boxShadow: [
          BoxShadow(
            color: LiquidPalette.primaryBlue.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: hasPhoto
          ? null
          : Text(
              name.isEmpty ? 'م' : name.characters.first,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 20),
            ),
    );
  }

  void _showDayDialog(BuildContext context, AppLocalizations l10n,
      int completed, int minutes, DailyOrderRecord? dayOrder) {
    final km = dayOrder == null
        ? '–'
        : '${WeekCalendar.formatKm(dayOrder.totalKm)} ${l10n.kmUnit}';
    showGlassDialog(
      context: context,
      title: Text(l10n.daySummary),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.completedOrdersChip(completed)),
          const SizedBox(height: 6),
          Text(
              '${l10n.weekHours}: ${WeekCalendar.formatHoursMinutes(minutes)}'),
          const SizedBox(height: 6),
          Text('${l10n.totalDistances}: $km'),
        ],
      ),
      actions: [
        GlassButton(
          label: l10n.close,
          primary: false,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }

  /// v25 middleman mode: when background tracking is running for a shared
  /// order (no navigation screen open), show a prominent banner that
  /// returns him to the order with one tap — so he can press
  /// "وصلت للعميل" / "وصلت للمارت" and the full round-trip is recorded.
  Widget _activeTrackingBanner(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    String todayKey,
    DatabaseService db,
  ) {
    final svc = ref.watch(deliveryTrackingServiceProvider);
    if (!svc.isTracking) return const SizedBox.shrink();
    final trackingId = svc.trackingOrderId;
    if (trackingId == null) return const SizedBox.shrink();
    OrderEntry? match;
    for (final e in db.orderEntries(todayKey)) {
      if (e.id == trackingId) {
        match = e;
        break;
      }
    }
    if (match == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Pressable(
        onTap: () => Navigator.of(context).push(
          SmoothPageRoute(
            builder: (_) => OrderDetailScreen(
              dateKey: todayKey,
              entryId: trackingId,
            ),
          ),
        ),
        // v27.20 Hero source: the active-order banner card flies to
        // the detail trip card (tag unique per order id).
        child: Hero(
          tag: orderDetailHeroTag(trackingId),
          child: Material(
            type: MaterialType.transparency,
            child: GlassCard(
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.local_shipping_rounded,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.activeOrderBanner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.activeOrderBannerTap,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            color:
                                text.bodySmall?.color?.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_left_rounded,
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _saturdayPrompt(
      BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    if (_saturdayPromptShown) return const SizedBox.shrink();
    final now = DateTime.now();
    if (now.weekday != DateTime.saturday) return const SizedBox.shrink();
    final db = ref.read(databaseServiceProvider);
    final nextStart = WeekCalendar.nextWeekStart(now);
    if (db.hasScheduleForWeek(nextStart)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.saturdayPromptTitle,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(l10n.saturdayPromptBody),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    label: l10n.createSchedule,
                    icon: Icons.calendar_month_rounded,
                    onPressed: () {
                      setState(() => _saturdayPromptShown = true);
                      context.go('/schedule');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() => _saturdayPromptShown = true),
                  child: Text(l10n.remindMeLater),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
