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

/// Religious-reminder choices. There is deliberately NO enabled
/// flag and NO pause here: the reminders are always on and cannot
/// be turned off or paused. The only user choices are the
/// interval (30/60/120 minutes), the content type, and whether
/// they make a sound / vibrate. A legacy stored interval outside
/// 30/60/120 (notably the old 0 = "off") resolves to 60 through
/// [effectiveIntervalMinutes], so old data can never silence them.
class ReligiousReminderSettings {
  const ReligiousReminderSettings({
    this.intervalMinutes = 60,
    this.contentType = ReminderContentType.all,
    this.sound = false,
    this.vibration = false,
    this.lastShownId,
    this.lastShownAt,
  });
  final int intervalMinutes; // 30, 60 or 120 (see effective getter)
  final ReminderContentType contentType;
  final bool sound;
  final bool vibration;
  final String? lastShownId;
  final DateTime? lastShownAt;

  int get effectiveIntervalMinutes =>
      (intervalMinutes == 30 || intervalMinutes == 60 || intervalMinutes == 120)
          ? intervalMinutes
          : 60;

  ReligiousReminderSettings copyWith({
    int? intervalMinutes,
    ReminderContentType? contentType,
    bool? sound,
    bool? vibration,
    String? lastShownId,
    DateTime? lastShownAt,
  }) {
    return ReligiousReminderSettings(
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      contentType: contentType ?? this.contentType,
      sound: sound ?? this.sound,
      vibration: vibration ?? this.vibration,
      lastShownId: lastShownId ?? this.lastShownId,
      lastShownAt: lastShownAt ?? this.lastShownAt,
    );
  }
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

  /// First due instant for this app-open session. The first
  /// reminder lands about two minutes after opening, unless one was
  /// shown recently enough that the selected interval has not yet
  /// elapsed (reopening quickly must not spam). Shift times play no
  /// part at all.
  DateTime nextDue({
    required ReligiousReminderSettings settings,
    required DateTime appOpenedAt,
  }) {
    var due = appOpenedAt.add(const Duration(minutes: 2));
    final last = settings.lastShownAt;
    if (last != null) {
      final afterLast =
          last.add(Duration(minutes: settings.effectiveIntervalMinutes));
      if (afterLast.isAfter(due)) due = afterLast;
    }
    return due;
  }

  bool shouldShow({
    required ReligiousReminderSettings settings,
    required DateTime now,
    required DateTime appOpenedAt,
    required bool appOpen,
    required bool activeOrderOrNavigation,
  }) {
    // Always on while the app is open: no shift window, no off or
    // pause state. Only app-closed/backgrounded and the safety
    // deferral (active order/navigation) hold a reminder back.
    if (!appOpen || activeOrderOrNavigation) return false;
    return !now.isBefore(nextDue(settings: settings, appOpenedAt: appOpenedAt));
  }

  ReminderItem? nextItem(ReligiousReminderSettings settings) {
    final pool = poolFor(settings);
    if (pool.isEmpty) return null;
    final lastIndex =
        pool.indexWhere((item) => item.id == settings.lastShownId);
    return pool[(lastIndex + 1) % pool.length];
  }
}
