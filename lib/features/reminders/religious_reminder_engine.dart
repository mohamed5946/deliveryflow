import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/logging/app_log_service.dart';
import '../../core/providers.dart';
import '../../core/tracking/delivery_tracking_service.dart';
import 'religious_reminders.dart';

/// Foreground engine for religious reminders.
///
/// Reminders are NOT bound to shift times and are NOT scheduled
/// with the OS: they send only while the app is running/open
/// (first about two minutes after opening, then every selected
/// interval), and stop when the app is closed/killed. A due
/// reminder is DEFERRED while an order/navigation is active, then
/// sent when the driver is free again — never interrupting driving.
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
  bool _deferLogged = false;
  bool _sending = false;
  bool _appOpen = true;
  final DateTime _appOpenedAt = DateTime.now();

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
    _appOpen = state == AppLifecycleState.resumed;
    if (_appOpen) _tick();
  }

  void _openDetail(String payload) {
    if (!mounted || !payload.startsWith('religious:')) return;
    final id = payload.substring('religious:'.length);
    if (religiousReminderById(id) == null) return;
    context.push('/religious-reminder?id=${Uri.encodeQueryComponent(id)}');
  }

  Future<void> _tick() async {
    if (!mounted || _sending) return;
    final settings = ref.read(settingsProvider);
    final tracking = ref.read(deliveryTrackingServiceProvider).isTracking;
    final log = ref.read(appLogServiceProvider);
    final notif = ref.read(notificationServiceProvider);

    // Always on while the app is open: no master switch, stored
    // off/paused state or interval-0 can stop the engine, and shift
    // times are irrelevant. A legacy interval outside 30/60/120
    // resolves to 60. Only app-closed/backgrounded and the safety
    // deferral (active order/navigation) hold a reminder back.
    final now = DateTime.now();
    final model = ReligiousReminderSettings(
      intervalMinutes: settings.effectiveReligiousReminderIntervalMinutes,
      contentType: ReminderContentType.values[settings
          .religiousReminderContentType
          .clamp(0, ReminderContentType.values.length - 1)],
      sound: settings.religiousReminderSound,
      vibration: settings.religiousReminderVibration,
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
      appOpenedAt: _appOpenedAt,
      appOpen: _appOpen,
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
      log.info(
          AppLogCategory.notifications,
          'Religious reminder sent (${item.id}, '
          'interval=${model.effectiveIntervalMinutes}m, always on)');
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
