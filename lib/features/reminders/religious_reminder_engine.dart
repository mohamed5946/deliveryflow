import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/date_time/week_calendar.dart';
import '../../core/logging/app_log_service.dart';
import '../../core/providers.dart';
import '../../core/tracking/delivery_tracking_service.dart';
import 'religious_reminders.dart';

/// Foreground engine for religious reminders.
///
/// Scheduled notifications (NotificationService.rescheduleAll) cover
/// the app-closed case during shift windows. This engine covers the
/// app-open case and enforces the safety rule: a due reminder is
/// DEFERRED while an order/navigation is active, then sent when the
/// driver is free again — never interrupting driving. When tracking
/// starts, pending scheduled religious reminders are cancelled and
/// rebuilt when it ends, so a scheduled one cannot fire mid-order.
class ReligiousReminderEngine extends ConsumerStatefulWidget {
  const ReligiousReminderEngine({super.key});

  @override
  ConsumerState<ReligiousReminderEngine> createState() =>
      _ReligiousReminderEngineState();
}

class _ReligiousReminderEngineState
    extends ConsumerState<ReligiousReminderEngine> with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<String>? _tapSub;
  bool _wasTracking = false;
  bool _deferLogged = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
    final notif = ref.read(notificationServiceProvider);
    _tapSub = notif.religiousTaps.listen(_openDetail);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = notif.takePendingReligiousTap();
      if (pending != null) _openDetail(pending);
      _tick();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  void _openDetail(String payload) {
    if (!mounted || !payload.startsWith('religious:')) return;
    final id = payload.substring('religious:'.length);
    if (religiousReminderById(id) == null) return;
    context.push('/religious-reminder?id=${Uri.encodeQueryComponent(id)}');
  }

  ShiftWindow? _currentShift(DateTime now) {
    final db = ref.read(databaseServiceProvider);
    for (final offset in [-1, 0]) {
      final day = WeekCalendar.addDays(now, offset);
      final sched = db
          .scheduleForWeek(day)
          ?.dailySchedules
          .where((d) => d.dateKey == WeekCalendar.dateKey(day))
          .firstOrNull;
      if (sched == null || !sched.isWorkingDay) continue;
      final window = shiftWindowFor(
          day: day,
          startMinutes: sched.startMinutes,
          endMinutes: sched.endMinutes);
      if (window.contains(now)) return window;
    }
    return null;
  }

  Future<void> _tick() async {
    if (!mounted || _sending) return;
    final settings = ref.read(settingsProvider);
    final tracking = ref.read(deliveryTrackingServiceProvider).isTracking;
    final log = ref.read(appLogServiceProvider);
    final notif = ref.read(notificationServiceProvider);

    if (tracking && !_wasTracking) {
      _wasTracking = true;
      // No scheduled religious reminder may fire mid-order/navigation.
      await notif.cancelReligiousReminders();
      log.info(AppLogCategory.notifications,
          'Religious reminders deferred: order/navigation active');
      return;
    }
    if (!tracking && _wasTracking) {
      _wasTracking = false;
      _deferLogged = false;
      // Rebuild the schedule now the driver is free; a due reminder
      // is then sent by the check below.
      await ref.read(settingsProvider.notifier).refreshReminders();
    }

    if (!settings.notificationsEnabled ||
        !settings.religiousRemindersEnabled ||
        settings.religiousReminderIntervalMinutes <= 0) {
      return;
    }
    final now = DateTime.now();
    final model = ReligiousReminderSettings(
      enabled: true,
      intervalMinutes: settings.religiousReminderIntervalMinutes,
      contentType: ReminderContentType.values[settings
          .religiousReminderContentType
          .clamp(0, ReminderContentType.values.length - 1)],
      sound: settings.religiousReminderSound,
      vibration: settings.religiousReminderVibration,
      pausedUntil: settings.religiousReminderPausedUntilMillis > 0
          ? DateTime.fromMillisecondsSinceEpoch(
              settings.religiousReminderPausedUntilMillis)
          : null,
      lastShownId: settings.religiousReminderLastShownId.isEmpty
          ? null
          : settings.religiousReminderLastShownId,
      lastShownAt: settings.religiousReminderLastShownAtMillis > 0
          ? DateTime.fromMillisecondsSinceEpoch(
              settings.religiousReminderLastShownAtMillis)
          : null,
    );
    const scheduler = ReligiousReminderScheduler();
    final due = scheduler.shouldShow(
      settings: model,
      now: now,
      shiftActive: _currentShift(now) != null,
      activeOrderOrNavigation: tracking,
    );
    if (!due) {
      if (tracking && !_deferLogged) {
        _deferLogged = true;
        log.info(AppLogCategory.notifications,
            'Religious reminder due but deferred (active order)');
      }
      return;
    }
    final item = scheduler.nextItem(model);
    if (item == null) return;
    _sending = true;
    try {
      await notif.showReligiousReminder(item: item, settings: model);
      await ref.read(settingsProvider.notifier).update((s) => s
        ..religiousReminderLastShownId = item.id
        ..religiousReminderLastShownAtMillis = now.millisecondsSinceEpoch);
      log.info(AppLogCategory.notifications,
          'Religious reminder sent (${item.id}, interval=${model.intervalMinutes}m)');
    } catch (e) {
      log.error(AppLogCategory.notifications,
          'Religious reminder send failed (${item.id})',
          error: e);
    } finally {
      _sending = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Full text + source screen opened by tapping a reminder.
class ReligiousReminderDetailScreen extends StatelessWidget {
  const ReligiousReminderDetailScreen({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final item = religiousReminderById(itemId);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('تذكير')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: item == null
            ? const Center(child: Text('التذكير غير موجود'))
            : Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          size: 40, color: scheme.primary),
                      const SizedBox(height: 16),
                      Text(
                        item.displayText,
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                                height: 1.7, fontWeight: FontWeight.w700),
                      ),
                      if (item.hasVerifiedSource) ...[
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 12),
                        Text(
                          item.source!,
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
