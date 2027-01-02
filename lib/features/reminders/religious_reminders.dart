enum ReminderContentType { salawat, istighfar, dhikr, hadith, all }

class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.type,
    required this.text,
    this.fullText,
    this.source,
  });
  final String id;
  final ReminderContentType type;
  final String text;
  final String? fullText;
  final String? source;

  String get displayText => fullText ?? text;
  bool get hasVerifiedSource => source != null && source!.trim().isNotEmpty;
}

/// Offline, verified-source content only. Hadith items must carry
/// collection + number in [ReminderItem.source]; the scheduler filters
/// out any hadith without one, so unverified text can never be shown.
const religiousReminderItems = <ReminderItem>[
  ReminderItem(
      id: 'salawat-1',
      type: ReminderContentType.salawat,
      text: 'صلِّ على النبي ﷺ'),
  ReminderItem(
      id: 'istighfar-1',
      type: ReminderContentType.istighfar,
      text: 'استغفر الله'),
  ReminderItem(
      id: 'dhikr-1',
      type: ReminderContentType.dhikr,
      text: 'سبحان الله وبحمده'),
  ReminderItem(
    id: 'hadith-subhanallah-wa-bihamdih',
    type: ReminderContentType.hadith,
    text: 'سبحان الله وبحمده، سبحان الله العظيم',
    fullText:
        'كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن: '
        'سبحان الله وبحمده، سبحان الله العظيم',
    source: 'متفق عليه: صحيح البخاري 6406 و6682، صحيح مسلم 2694',
  ),
  ReminderItem(
      id: 'dhikr-2',
      type: ReminderContentType.dhikr,
      text: 'لا حول ولا قوة إلا بالله'),
  ReminderItem(
    id: 'hadith-good-speech',
    type: ReminderContentType.hadith,
    text: 'فليقل خيرًا أو ليصمت',
    fullText: 'من كان يؤمن بالله واليوم الآخر فلا يؤذ جاره، ومن كان يؤمن بالله '
        'واليوم الآخر فليكرم ضيفه، ومن كان يؤمن بالله واليوم الآخر فليقل '
        'خيرًا أو ليصمت',
    source: 'متفق عليه: صحيح البخاري 6018، صحيح مسلم 47',
  ),
  ReminderItem(
    id: 'hadith-sincerity',
    type: ReminderContentType.hadith,
    text: 'الدين النصيحة',
    fullText: 'الدين النصيحة. قلنا: لمن؟ قال: لله ولكتابه ولرسوله ولأئمة '
        'المسلمين وعامتهم',
    source: 'صحيح مسلم 55',
  ),
];

ReminderItem? religiousReminderById(String id) {
  for (final item in religiousReminderItems) {
    if (item.id == id) return item;
  }
  return null;
}

class ReligiousReminderSettings {
  const ReligiousReminderSettings({
    this.enabled = false,
    this.intervalMinutes = 60,
    this.contentType = ReminderContentType.all,
    this.sound = false,
    this.vibration = false,
    this.pausedUntil,
    this.lastShownId,
    this.lastShownAt,
  });
  final bool enabled;
  final int intervalMinutes; // 30, 60, 120; 0 means off
  final ReminderContentType contentType;
  final bool sound;
  final bool vibration;
  final DateTime? pausedUntil;
  final String? lastShownId;
  final DateTime? lastShownAt;

  bool get isOn => enabled && intervalMinutes > 0;

  bool isPausedAt(DateTime now) =>
      pausedUntil != null && now.isBefore(pausedUntil!);

  ReligiousReminderSettings copyWith({
    bool? enabled,
    int? intervalMinutes,
    ReminderContentType? contentType,
    bool? sound,
    bool? vibration,
    DateTime? pausedUntil,
    bool clearPausedUntil = false,
    String? lastShownId,
    DateTime? lastShownAt,
  }) {
    return ReligiousReminderSettings(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      contentType: contentType ?? this.contentType,
      sound: sound ?? this.sound,
      vibration: vibration ?? this.vibration,
      pausedUntil: clearPausedUntil ? null : (pausedUntil ?? this.pausedUntil),
      lastShownId: lastShownId ?? this.lastShownId,
      lastShownAt: lastShownAt ?? this.lastShownAt,
    );
  }
}

/// One planned shift window (local wall-clock).
class ShiftWindow {
  const ShiftWindow(this.start, this.end);
  final DateTime start;
  final DateTime end;
  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
}

/// Builds the shift window for a schedule day. Overnight shifts
/// (end <= start) end on the following day.
ShiftWindow shiftWindowFor({
  required DateTime day,
  required int startMinutes,
  required int endMinutes,
}) {
  final base = DateTime(day.year, day.month, day.day);
  final start = base.add(Duration(minutes: startMinutes));
  var end = base.add(Duration(minutes: endMinutes));
  if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
  return ShiftWindow(start, end);
}

class PlannedReligiousReminder {
  const PlannedReligiousReminder(this.when, this.item);
  final DateTime when;
  final ReminderItem item;
}

class ReligiousReminderScheduler {
  const ReligiousReminderScheduler();

  List<ReminderItem> poolFor(ReligiousReminderSettings settings) =>
      religiousReminderItems.where((item) {
        if (item.type == ReminderContentType.hadith &&
            !item.hasVerifiedSource) {
          return false;
        }
        return settings.contentType == ReminderContentType.all ||
            item.type == settings.contentType;
      }).toList();

  bool shouldShow({
    required ReligiousReminderSettings settings,
    required DateTime now,
    required bool shiftActive,
    required bool activeOrderOrNavigation,
  }) {
    if (!settings.isOn || !shiftActive || activeOrderOrNavigation) {
      return false;
    }
    if (settings.isPausedAt(now)) return false;
    final last = settings.lastShownAt;
    if (last == null) return true;
    return !now.isBefore(last.add(Duration(minutes: settings.intervalMinutes)));
  }

  ReminderItem? nextItem(ReligiousReminderSettings settings) {
    final pool = poolFor(settings);
    if (pool.isEmpty) return null;
    final lastIndex =
        pool.indexWhere((item) => item.id == settings.lastShownId);
    return pool[(lastIndex + 1) % pool.length];
  }

  /// Future due instants inside [windows], rotating content with no
  /// immediate repeat. The first reminder of a shift lands one interval
  /// after the later of (shift start, last shown, pause end); when the
  /// driver is already mid-shift and nothing was ever shown, the first
  /// one is due shortly after [now] so enabling actually sends.
  List<PlannedReligiousReminder> plan({
    required ReligiousReminderSettings settings,
    required DateTime now,
    required List<ShiftWindow> windows,
    int maxCount = 160,
  }) {
    if (!settings.isOn) return const [];
    final pool = poolFor(settings);
    if (pool.isEmpty) return const [];
    final interval = Duration(minutes: settings.intervalMinutes);
    var cursorId = settings.lastShownId;
    final planned = <PlannedReligiousReminder>[];
    final sorted = [...windows]..sort((a, b) => a.start.compareTo(b.start));
    DateTime? previousDue = settings.lastShownAt;
    for (final window in sorted) {
      if (!window.end.isAfter(now)) continue;
      var due = window.start.add(interval);
      if (previousDue != null) {
        final afterLast = previousDue.add(interval);
        if (afterLast.isAfter(due)) due = afterLast;
      } else if (window.contains(now)) {
        final soon = now.add(const Duration(minutes: 2));
        if (soon.isBefore(due)) due = soon;
      }
      if (settings.pausedUntil != null && due.isBefore(settings.pausedUntil!)) {
        due = settings.pausedUntil!.add(const Duration(minutes: 1));
      }
      while (due.isBefore(window.end) && planned.length < maxCount) {
        if (due.isAfter(now)) {
          final idx = pool.indexWhere((i) => i.id == cursorId);
          final item = pool[(idx + 1) % pool.length];
          planned.add(PlannedReligiousReminder(due, item));
          cursorId = item.id;
        }
        previousDue = due;
        due = due.add(interval);
        if (settings.pausedUntil != null &&
            due.isBefore(settings.pausedUntil!)) {
          due = settings.pausedUntil!.add(const Duration(minutes: 1));
        }
      }
      if (planned.length >= maxCount) break;
    }
    return planned;
  }
}
