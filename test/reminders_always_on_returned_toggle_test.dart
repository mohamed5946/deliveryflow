import 'dart:io';

import 'package:deliveryflow/core/database/database_service.dart';
import 'package:deliveryflow/core/database/models.dart';
import 'package:deliveryflow/core/notifications/notification_service.dart';
import 'package:deliveryflow/core/providers.dart';
import 'package:deliveryflow/features/profile/profile_screen.dart';
import 'package:deliveryflow/features/reminders/religious_reminders.dart';
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:deliveryflow/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Regression tests for two field reports:
///
/// 1. Religious reminders are ALWAYS ON and cannot be turned off:
///    no master off switch, no off interval, no pause. A legacy
///    stored off/paused/interval-0 state (and even the ordinary
///    notifications master switch being off) must still schedule
///    them; interval/content/sound/vibration choices remain.
///
/// 2. "Returned/cancelled count as normal" would not turn ON.
///    Root cause: the profile switch called
///    DatabaseService.setCountReturnedAsNormal directly, bypassing
///    SettingsNotifier. The switch reads settingsProvider state,
///    which stayed OFF (snap-back), salary surfaces never saw ON,
///    and the next unrelated settings save — applying to the stale
///    state copy — overwrote the stored ON back to OFF.
void main() {
  late Directory tmp;
  late DatabaseService db;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('df_always_on_');
    db = DatabaseService();
    await db.init(hivePath: tmp.path);
  });

  tearDown(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  int at(int hour) => DateTime(2026, 12, 10, hour).millisecondsSinceEpoch;

  Future<OrderEntry> completeOrder(int hour) async {
    final e = await db.addOrderEntry(
      dateKey: '2026-12-10',
      timestampMillis: at(hour),
      createdAtMillis: at(hour),
    );
    await db.updateOrderEntry(dateKey: '2026-12-10', entryId: e.id, status: 3);
    return e;
  }

  group('returned/cancelled count as normal toggle', () {
    test(
        'turns ON through the notifier, survives an unrelated '
        'settings save, and pays returned+cancelled in salary', () async {
      // One completed, one returned, one cancelled order.
      await completeOrder(9);
      final returned = await completeOrder(10);
      await db.markOrderReturned(dateKey: '2026-12-10', entryId: returned.id);
      final cancelled = await db.addOrderEntry(
        dateKey: '2026-12-10',
        timestampMillis: at(11),
        createdAtMillis: at(11),
      );
      await db.updateOrderEntry(
          dateKey: '2026-12-10', entryId: cancelled.id, status: 2);
      await db.markOrderCancelled(dateKey: '2026-12-10', entryId: cancelled.id);
      await db.finishCancelledReturn(
          dateKey: '2026-12-10', entryId: cancelled.id);

      final container = ProviderContainer(overrides: [
        databaseServiceProvider.overrideWithValue(db),
        notificationServiceProvider.overrideWithValue(NotificationService()),
      ]);
      addTearDown(container.dispose);
      final notifier = container.read(settingsProvider.notifier);

      // An unrelated settings change first: this is what made the
      // provider state copy diverge from the stored row, exposing
      // the bug (before any save they were the same object).
      await notifier.update((s) => s..displayName = 'Mohamed');
      expect(container.read(settingsProvider).countReturnedAsNormal, isFalse);

      // OFF: only the completed order pays (1 x 10 + 1 paid day x 100).
      var report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 1);
      expect(report.salaryTotal(orderPrice: 10, dailyFixedPay: 100), 110);

      // Turn ON the way the profile switch now does.
      await notifier.setCountReturnedAsNormal(true);
      expect(container.read(settingsProvider).countReturnedAsNormal, isTrue,
          reason: 'switch state must actually turn ON');
      expect(db.settings.countReturnedAsNormal, isTrue);
      expect(db.orderRecord('2026-12-10')!.completedOrders, 3);

      // ON: returned + cancelled pay like normal orders.
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 3);
      expect(report.salaryTotal(orderPrice: 10, dailyFixedPay: 100), 130);

      // An unrelated settings save afterwards must NOT revert it
      // (the old stale-state save overwrote ON back to OFF).
      await notifier.update((s) => s..displayName = 'Mohamed El Sayed');
      expect(container.read(settingsProvider).countReturnedAsNormal, isTrue);
      expect(db.settings.countReturnedAsNormal, isTrue);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 3);
      expect(report.salaryTotal(orderPrice: 10, dailyFixedPay: 100), 130);

      // And OFF again re-balances back down.
      await notifier.setCountReturnedAsNormal(false);
      expect(container.read(settingsProvider).countReturnedAsNormal, isFalse);
      expect(db.settings.countReturnedAsNormal, isFalse);
      report = db.buildWeeklyReport(DateTime(2026, 12, 10));
      expect(report.totalOrders, 1);
      expect(report.salaryTotal(orderPrice: 10, dailyFixedPay: 100), 110);
    });
  });

  group('religious reminders always on', () {
    test('legacy off/paused/interval-0 state heals on save and read', () async {
      final s = db.settings
        ..religiousRemindersEnabled = false
        ..religiousReminderIntervalMinutes = 0
        ..religiousReminderPausedUntilMillis =
            DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
      await db.saveSettings(s);
      expect(db.settings.religiousRemindersEnabled, isTrue);
      expect(db.settings.religiousReminderIntervalMinutes, 60);
      expect(db.settings.religiousReminderPausedUntilMillis, 0);

      // A backup JSON carrying the old off state reads back ON.
      final back = UserSettings.fromJson(const {
        'religiousRemindersEnabled': false,
        'religiousReminderIntervalMinutes': 0,
        'religiousReminderPausedUntilMillis': 9999999999999,
      });
      expect(back.religiousRemindersEnabled, isTrue);
      expect(back.effectiveReligiousReminderIntervalMinutes, 60);
      expect(back.religiousReminderPausedUntilMillis, 0);

      // Defaults are ON.
      expect(UserSettings().religiousRemindersEnabled, isTrue);
      expect(UserSettings.fromJson(const {}).religiousRemindersEnabled, isTrue);
    });

    test('scheduler sends while app open, outside shift, legacy off', () {
      const scheduler = ReligiousReminderScheduler();
      final opened = DateTime(2027, 1, 2, 13, 5);
      // Interval 0 was the old "off": it now resolves to 60.
      const legacyOff = ReligiousReminderSettings(intervalMinutes: 0);
      expect(legacyOff.effectiveIntervalMinutes, 60);
      // Outside shift hours, app open: due ~2 minutes after opening.
      expect(
        scheduler.shouldShow(
          settings: legacyOff,
          now: opened.add(const Duration(minutes: 2)),
          appOpenedAt: opened,
          appOpen: true,
          activeOrderOrNavigation: false,
        ),
        isTrue,
      );
      // Safety deferral and app-closed still hold it back.
      expect(
        scheduler.shouldShow(
          settings: legacyOff,
          now: opened.add(const Duration(hours: 2)),
          appOpenedAt: opened,
          appOpen: true,
          activeOrderOrNavigation: true,
        ),
        isFalse,
      );
      expect(
        scheduler.shouldShow(
          settings: legacyOff,
          now: opened.add(const Duration(hours: 2)),
          appOpenedAt: opened,
          appOpen: false,
          activeOrderOrNavigation: false,
        ),
        isFalse,
      );
    });

    test(
        'rescheduleAll schedules NO religious reminders (app-open '
        'only, never app-closed/shift-bound)', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // NotificationService.init does this in the app before any
      // rescheduleAll call.
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.UTC);
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
          calls.add(call);
          switch (call.method) {
            case 'canScheduleExactNotifications':
            case 'requestExactAlarmsPermission':
            case 'requestNotificationsPermission':
              return true;
            case 'pendingNotificationRequests':
              return <Object>[];
            default:
              return null;
          }
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('dexterous.com/flutter/local_notifications'),
          null));

      final settings = UserSettings(
        notificationsEnabled: false,
        religiousRemindersEnabled: false,
        religiousReminderIntervalMinutes: 0,
        religiousReminderPausedUntilMillis:
            DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      await NotificationService().rescheduleAll(
        settings: settings,
        hasOrderRecord: (_) => false,
        isWorkingDay: (_) => true,
        scheduleForDate: (key) => DailySchedule(
          dateKey: key,
          isWorkingDay: true,
          startMinutes: 0,
          endMinutes: 23 * 60 + 59,
        ),
      );

      final scheduled =
          calls.where((c) => c.method == 'zonedSchedule').toList();
      // Religious reminders send only from the foreground engine
      // while the app is open; nothing is OS-scheduled for when the
      // app is closed, and ordinary reminders stay gated by the
      // master notifications switch (off here).
      expect(scheduled, isEmpty,
          reason: 'no app-closed religious schedule may exist');
    });
  });

  group('profile UI', () {
    Future<void> pumpProfile(WidgetTester tester) async {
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
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> tapAndWait(
        WidgetTester tester, Finder finder, bool Function() done) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() async {
        await tester.tap(finder);
        for (var i = 0; i < 50; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump(const Duration(milliseconds: 100));
          if (done()) break;
        }
        await tester.pump(const Duration(milliseconds: 300));
      });
      await tester.pump();
    }

    testWidgets(
        'religious master is a disabled ON switch; interval/content '
        'stay; no off interval and no pause controls', (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // Legacy silenced state in the store.
      await tester.runAsync(() async {
        final s = db.settings
          ..religiousRemindersEnabled = false
          ..religiousReminderIntervalMinutes = 0
          ..religiousReminderPausedUntilMillis = DateTime.now()
              .add(const Duration(days: 1))
              .millisecondsSinceEpoch;
        await db.saveSettings(s);
      });
      await pumpProfile(tester);
      await tester.ensureVisible(find.text('الإشعارات'));
      await tester.tap(find.text('الإشعارات'));
      await tester.pumpAndSettle();

      final master = find.byKey(const ValueKey('religiousAlwaysOnToggle'));
      expect(master, findsOneWidget);
      final masterSwitch = tester.widget<Switch>(
          find.descendant(of: master, matching: find.byType(Switch)));
      expect(masterSwitch.value, isTrue, reason: 'always ON');
      expect(masterSwitch.onChanged, isNull, reason: 'cannot be turned off');
      expect(
          find.byKey(const ValueKey('religiousEnabledToggle')), findsNothing);

      // Interval + content choices are visible without enabling
      // anything first, and there is no off/pause control anywhere.
      expect(
          find.byKey(const ValueKey('religiousInterval-30')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('religiousInterval-60')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('religiousInterval-120')), findsOneWidget);
      expect(find.byKey(const ValueKey('religiousInterval-0')), findsNothing);
      expect(
          find.byKey(const ValueKey('religiousContent-all')), findsOneWidget);
      for (final gone in [
        'إيقاف مؤقت',
        'إيقاف ساعة',
        'إيقاف لآخر اليوم',
        'إيقاف لنهاية الشيفت',
        'استئناف التذكيرات',
      ]) {
        expect(find.text(gone), findsNothing, reason: gone);
      }

      // Interval choice still persists (and keeps the healed ON state).
      await tapAndWait(
          tester,
          find.byKey(const ValueKey('religiousInterval-30')),
          () => db.settings.religiousReminderIntervalMinutes == 30);
      expect(db.settings.religiousReminderIntervalMinutes, 30);
      expect(db.settings.religiousRemindersEnabled, isTrue);
      expect(db.settings.religiousReminderPausedUntilMillis, 0);
    });

    testWidgets('returned/cancelled switch turns ON and stays ON',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await pumpProfile(tester);
      await tester.ensureVisible(find.text('الإشعارات'));
      await tester.tap(find.text('الإشعارات'));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester,
          find.byKey(const ValueKey('religiousInterval-30')),
          () => db.settings.religiousReminderIntervalMinutes == 30);
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('المرتب'));
      await tester.tap(find.text('المرتب'));
      await tester.pumpAndSettle();

      final toggle = find.byKey(const ValueKey('countReturnedAsNormalToggle'));
      expect(toggle, findsOneWidget);
      Switch switchOf() => tester.widget<Switch>(
          find.descendant(of: toggle, matching: find.byType(Switch)));
      expect(switchOf().value, isFalse);

      await tapAndWait(tester, toggle, () => db.settings.countReturnedAsNormal);
      expect(db.settings.countReturnedAsNormal, isTrue);
      expect(switchOf().value, isTrue,
          reason: 'switch must show ON, not snap back OFF');

      // Another unrelated settings change must not revert it.
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('الإشعارات'));
      await tester.tap(find.text('الإشعارات'));
      await tester.pumpAndSettle();
      await tapAndWait(
          tester,
          find.byKey(const ValueKey('religiousInterval-60')),
          () => db.settings.religiousReminderIntervalMinutes == 60);
      expect(db.settings.countReturnedAsNormal, isTrue);
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('المرتب'));
      await tester.tap(find.text('المرتب'));
      await tester.pumpAndSettle();
      expect(switchOf().value, isTrue);
    });
  });
}
