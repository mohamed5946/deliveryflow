import 'package:deliveryflow/features/reminders/religious_reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scheduler = ReligiousReminderScheduler();
  final opened = DateTime(2027, 1, 2, 13, 5); // outside any shift

  test('outside shift, app open: first reminder about 2 min after opening', () {
    const settings = ReligiousReminderSettings(intervalMinutes: 30);
    expect(scheduler.nextDue(settings: settings, appOpenedAt: opened),
        DateTime(2027, 1, 2, 13, 7));
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: DateTime(2027, 1, 2, 13, 6),
            appOpenedAt: opened,
            appOpen: true,
            activeOrderOrNavigation: false),
        isFalse);
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: DateTime(2027, 1, 2, 13, 7),
            appOpenedAt: opened,
            appOpen: true,
            activeOrderOrNavigation: false),
        isTrue);
  });

  test('app closed/backgrounded never sends; order/navigation defers', () {
    const settings = ReligiousReminderSettings(intervalMinutes: 30);
    final due = DateTime(2027, 1, 2, 14);
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: due,
            appOpenedAt: opened,
            appOpen: false,
            activeOrderOrNavigation: false),
        isFalse);
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: due,
            appOpenedAt: opened,
            appOpen: true,
            activeOrderOrNavigation: true),
        isFalse);
  });

  test('then every selected interval; reopening quickly does not spam', () {
    // Shown at 13:07 with a 30-minute interval.
    final shown = ReligiousReminderSettings(
        intervalMinutes: 30,
        lastShownAt: DateTime(2027, 1, 2, 13, 7),
        lastShownId: 'salawat-1');
    // Still open: next at 13:37.
    expect(scheduler.nextDue(settings: shown, appOpenedAt: opened),
        DateTime(2027, 1, 2, 13, 37));
    // Closed and reopened at 13:20: no immediate duplicate; the
    // interval from the last shown reminder still governs.
    final reopened = DateTime(2027, 1, 2, 13, 20);
    expect(scheduler.nextDue(settings: shown, appOpenedAt: reopened),
        DateTime(2027, 1, 2, 13, 37));
    expect(
        scheduler.shouldShow(
            settings: shown,
            now: DateTime(2027, 1, 2, 13, 22),
            appOpenedAt: reopened,
            appOpen: true,
            activeOrderOrNavigation: false),
        isFalse);
    // Reopened long after the interval: first lands ~2 min in.
    final later = DateTime(2027, 1, 2, 16);
    expect(scheduler.nextDue(settings: shown, appOpenedAt: later),
        DateTime(2027, 1, 2, 16, 2));
    // Rotation never repeats back-to-back.
    expect(scheduler.nextItem(shown)?.id, 'istighfar-1');
  });

  test('legacy off interval resolves to 60 and still sends while open', () {
    const legacyOff = ReligiousReminderSettings(intervalMinutes: 0);
    expect(legacyOff.effectiveIntervalMinutes, 60);
    expect(
        scheduler.shouldShow(
            settings: legacyOff,
            now: opened.add(const Duration(minutes: 2)),
            appOpenedAt: opened,
            appOpen: true,
            activeOrderOrNavigation: false),
        isTrue);
  });

  test('verified hadith sources only', () {
    for (final item in religiousReminderItems
        .where((i) => i.type == ReminderContentType.hadith)) {
      expect(item.hasVerifiedSource, isTrue, reason: item.id);
      expect(item.source, contains(RegExp(r'\d')));
    }
    expect(religiousReminderById('hadith-subhanallah-wa-bihamdih')?.text,
        'سبحان الله وبحمده، سبحان الله العظيم');
    const settings =
        ReligiousReminderSettings(contentType: ReminderContentType.hadith);
    expect(scheduler.nextItem(settings)?.source, contains('صحيح البخاري'));
  });
}
