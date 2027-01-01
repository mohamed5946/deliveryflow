import 'package:deliveryflow/features/reminders/religious_reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scheduler = ReligiousReminderScheduler();
  final now = DateTime(2027, 1, 1, 12);

  test('does not interrupt active order/navigation or paused shift', () {
    const settings =
        ReligiousReminderSettings(enabled: true, intervalMinutes: 30);
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: now,
            shiftActive: true,
            activeOrderOrNavigation: true),
        isFalse);
    expect(
        scheduler.shouldShow(
            settings: ReligiousReminderSettings(
                enabled: true,
                intervalMinutes: 30,
                pausedUntil: now.add(const Duration(hours: 1))),
            now: now,
            shiftActive: true,
            activeOrderOrNavigation: false),
        isFalse);
  });

  test('respects interval and rotates without immediate repeat', () {
    final settings = ReligiousReminderSettings(
        enabled: true,
        intervalMinutes: 60,
        lastShownAt: now.subtract(const Duration(minutes: 59)),
        lastShownId: 'salawat-1');
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: now,
            shiftActive: true,
            activeOrderOrNavigation: false),
        isFalse);
    expect(scheduler.nextItem(settings)?.id, 'istighfar-1');
  });

  test('hadith pool only returns verified source content', () {
    const settings = ReligiousReminderSettings(
        enabled: true, contentType: ReminderContentType.hadith);
    expect(scheduler.nextItem(settings)?.text,
        'سبحان الله وبحمده، سبحان الله العظيم');
    expect(scheduler.nextItem(settings)?.source, contains('صحيح البخاري'));
  });
}
