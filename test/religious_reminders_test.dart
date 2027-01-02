import 'package:deliveryflow/features/reminders/religious_reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scheduler = ReligiousReminderScheduler();
  final now = DateTime(2027, 1, 1, 12);

  test('does not interrupt active order/navigation; always on otherwise', () {
    const settings = ReligiousReminderSettings(intervalMinutes: 30);
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: now,
            shiftActive: true,
            activeOrderOrNavigation: true),
        isFalse);
    // No off/pause state exists: free + in shift means it shows.
    expect(
        scheduler.shouldShow(
            settings: settings,
            now: now,
            shiftActive: true,
            activeOrderOrNavigation: false),
        isTrue);
  });

  test('respects interval and rotates without immediate repeat', () {
    final settings = ReligiousReminderSettings(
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

  test('plan sends during shift, rotates; legacy off interval plans at 60', () {
    final window = shiftWindowFor(
        day: DateTime(2027, 1, 1), startMinutes: 18 * 60, endMinutes: 23 * 60);
    const settings = ReligiousReminderSettings(intervalMinutes: 60);
    final planned = scheduler.plan(
        settings: settings,
        now: DateTime(2027, 1, 1, 18, 5),
        windows: [window]);
    expect(planned, isNotEmpty);
    expect(planned.first.when, DateTime(2027, 1, 1, 18, 7));
    for (var i = 1; i < planned.length; i++) {
      expect(planned[i].item.id, isNot(planned[i - 1].item.id));
      expect(planned[i].when.isBefore(window.end), isTrue);
    }
    // Interval 0 was the old "off": always-on means it resolves to
    // the 60-minute default and still plans reminders.
    final legacyOff = scheduler.plan(
        settings: const ReligiousReminderSettings(intervalMinutes: 0),
        now: DateTime(2027, 1, 1, 18, 5),
        windows: [window]);
    expect(legacyOff, isNotEmpty);
    expect(legacyOff.first.when, DateTime(2027, 1, 1, 18, 7));
  });

  test('overnight shift window and verified hadith sources', () {
    final w = shiftWindowFor(
        day: DateTime(2027, 1, 1), startMinutes: 20 * 60, endMinutes: 2 * 60);
    expect(w.end, DateTime(2027, 1, 2, 2));
    expect(w.contains(DateTime(2027, 1, 2, 1)), isTrue);
    for (final item in religiousReminderItems
        .where((i) => i.type == ReminderContentType.hadith)) {
      expect(item.hasVerifiedSource, isTrue, reason: item.id);
      expect(item.source, contains(RegExp(r'\d')));
    }
    expect(religiousReminderById('hadith-subhanallah-wa-bihamdih')?.text,
        'سبحان الله وبحمده، سبحان الله العظيم');
  });

  test('hadith pool only returns verified source content', () {
    const settings =
        ReligiousReminderSettings(contentType: ReminderContentType.hadith);
    expect(scheduler.nextItem(settings)?.text,
        'سبحان الله وبحمده، سبحان الله العظيم');
    expect(scheduler.nextItem(settings)?.source, contains('صحيح البخاري'));
  });
}
