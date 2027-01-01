enum ReminderContentType { salawat, istighfar, dhikr, hadith, all }

class ReminderItem {
  const ReminderItem(
      {required this.id, required this.type, required this.text, this.source});
  final String id;
  final ReminderContentType type;
  final String text;
  final String? source;
}

/// Verified-source gate: hadith items must carry collection/number/reference
/// in [ReminderItem.source].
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
      source:
          'متفق عليه: صحيح البخاري 6406 و6682، صحيح مسلم 2694؛ https://dorar.net/h/78xTy5F6/osoul'),
  ReminderItem(
      id: 'dhikr-2',
      type: ReminderContentType.dhikr,
      text: 'لا حول ولا قوة إلا بالله'),
];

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

class ReligiousReminderScheduler {
  const ReligiousReminderScheduler();

  bool shouldShow({
    required ReligiousReminderSettings settings,
    required DateTime now,
    required bool shiftActive,
    required bool activeOrderOrNavigation,
  }) {
    if (!settings.isOn || !shiftActive || activeOrderOrNavigation) return false;
    if (settings.pausedUntil != null && now.isBefore(settings.pausedUntil!))
      return false;
    final last = settings.lastShownAt;
    if (last == null) return true;
    return !now.isBefore(last.add(Duration(minutes: settings.intervalMinutes)));
  }

  ReminderItem? nextItem(ReligiousReminderSettings settings) {
    final pool = religiousReminderItems.where((item) {
      if (item.type == ReminderContentType.hadith &&
          (item.source == null || item.source!.trim().isEmpty)) return false;
      return settings.contentType == ReminderContentType.all ||
          item.type == settings.contentType;
    }).toList();
    if (pool.isEmpty) return null;
    final lastIndex =
        pool.indexWhere((item) => item.id == settings.lastShownId);
    return pool[(lastIndex + 1) % pool.length];
  }
}
