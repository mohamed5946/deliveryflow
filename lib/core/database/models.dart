import 'package:hive/hive.dart';

import '../date_time/week_calendar.dart';
import 'bonus_periods.dart';

export 'bonus_periods.dart';

/// Schema version for migrations. Bump when a model changes shape.
const int kSchemaVersion = 11;

// ---------------------------------------------------------------------------
// UserSettings (typeId 0)
// ---------------------------------------------------------------------------

@HiveType(typeId: 0)
class UserSettings extends HiveObject {
  @HiveField(0)
  String displayName;
  @HiveField(1)
  String languageCode; // 'ar' | 'en'
  @HiveField(2)
  int themeMode; // 0=system, 1=light, 2=dark
  @HiveField(3)
  int dailyReminderHour;
  @HiveField(4)
  int dailyReminderMinute;
  @HiveField(5)
  bool dailyReminderEnabled;
  @HiveField(6)
  int scheduleReminderHour;
  @HiveField(7)
  int scheduleReminderMinute;
  @HiveField(8)
  bool scheduleReminderEnabled;
  @HiveField(9)
  int reportReminderHour;
  @HiveField(10)
  int reportReminderMinute;
  @HiveField(11)
  bool reportReminderEnabled;
  @HiveField(12)
  int followUpReminderHour;
  @HiveField(13)
  int followUpReminderMinute;
  @HiveField(14)
  bool followUpReminderEnabled;
  @HiveField(15)
  int? weeklyOrderGoal;
  @HiveField(16)
  double? weeklyWorkHoursGoal;
  @HiveField(17)
  int defaultBreakDurationMinutes;
  @HiveField(18)
  bool notificationsEnabled;
  @HiveField(19)
  bool onboardingDone;
  @HiveField(20)
  int themePreset; // index into AppThemePreset.all
  @HiveField(21)
  double? orderPrice; // EGP per order (salary calc)
  @HiveField(22)
  double? dailyFixedPay; // EGP per attended day (salary calc)
  @HiveField(23)
  String photoPath; // absolute path of the saved profile photo ('', if none)
  @HiveField(24)
  List<String>
      readNotificationIds; // completed-order notification ids marked read
  @HiveField(25)
  List<String> dismissedNotificationIds; // swiped-away notification ids
  @HiveField(26)
  bool registered; // first-launch registration-code gate accepted
  @HiveField(27)
  int autoNavMode; // 0=in-app navigation, 1=Google Maps middleman (default since v27)
  @HiveField(28)
  bool shiftEndReminderEnabled; // v26: remind at shift end to log orders
  @HiveField(29)
  bool developerModeUnlocked; // v27.4: diagnostics tools gate (asked once)
  // --- Distance bonus (v27.5) ---
  @HiveField(30)
  bool distanceBonusEnabled; // v27.16: CURRENT toggle state (display
  // only for salary math — periods are the source of truth). A week
  // may override the period outcome for that week only.
  @HiveField(31)
  double distanceBonusTier1Km;
  @HiveField(32)
  double distanceBonusTier1Egp;
  @HiveField(33)
  double distanceBonusTier2Km;
  @HiveField(34)
  double distanceBonusTier2Egp;
  @HiveField(35)
  double distanceBonusTier3Km;
  @HiveField(36)
  double distanceBonusTier3Egp;
  @HiveField(37)
  Map<String, bool>
      distanceBonusWeekOverrides; // weekStartKey -> on/off for that week only
  // --- Flat per-order bonus (v27.6) ---
  @HiveField(38)
  double flatOrderBonusEgp; // EGP added to EVERY counted order (0 = off)
  // --- Learned mart location (v27.8) ---
  @HiveField(39)
  double? martLat; // saved mart geofence target (return-leg arrival)
  @HiveField(40)
  double? martLng;
  @HiveField(41)
  int martObservationCount; // observations folded into the saved mart
  @HiveField(42)
  double? martCandidateLat; // pending cluster centre (not yet a mart)
  @HiveField(43)
  double? martCandidateLng;
  @HiveField(44)
  int martCandidateCount; // observations in the pending cluster
  // --- Manual mart override (v27.9) ---
  @HiveField(45)
  bool martManual; // mart pinned by hand on the map — learning must not move it
  // --- Time format (v27.12) ---
  @HiveField(46)
  int timeFormat; // 0=system (pre-v27.12 TimeOfDay.format behaviour),
  // 1=24-hour, 2=12-hour. Default 0 preserves existing rendering.
  // --- Bonus effective-instant periods (v27.16 date-based,
  // v27.17 instant-based) ---
  // JSON-encoded period lists (see bonus_periods.dart). Stored as
  // strings so the Hive adapter gains plain fields only. v27.16
  // date JSON is converted honestly to instants by the decoders.
  @HiveField(47)
  String flatBonusPeriodsJson;
  @HiveField(48)
  String distanceBonusPeriodsJson;
  @HiveField(49)
  bool bonusPeriodsMigrated; // true once the first-run migration
  // has run (pre-existing values) or the settings were created
  // fresh on v27.16+ (nothing to migrate). Fresh settings carry NO
  // periods: all bonuses default to 0/off.
  // --- App lock (v27.24) ---
  @HiveField(50)
  bool appLockEnabled; // v27.24: fingerprint/device-credential lock on
  // every foreground entry (Instagram-style). Default OFF; missing
  // field on pre-v27.24 rows reads as false, so no migration needed.
  @HiveField(52)
  String? cloudMigratedUid; // v27.33: UID whose first-login cloud
  // migration already uploaded the device's local data (null = never
  // migrated). Additive only: old rows read null, so no wipe, and the
  // marker makes migration upload-once per account, never duplicated.
  @HiveField(53)
  int lastOldWeekPurgeMillis; // v27.39: epoch ms of the last
  // successful old-week purge (0 = never). The purge runs at most
  // once a day, so re-opening the app does not re-issue deletes for
  // weeks that are already gone.
  // --- Per-order time pricing (v27.40) ---
  @HiveField(54)
  bool perOrderPricingEnabled; // when true, the order price comes
  // from time-of-day periods (orderPricePeriodsJson) instead of the
  // fixed orderPrice, and there is no daily fixed pay. Bonuses
  // (flat + distance + manual) still apply on top, in both modes.
  @HiveField(55)
  String orderPricePeriodsJson; // JSON-encoded OrderPricePeriod list;
  // empty = the defaults (08:00–20:00 = 61 EGP, 20:00–08:00 = 81 EGP).
  // --- Returned/cancelled counting (v27.40) ---
  @HiveField(56)
  bool countReturnedAsNormal; // when true, returned/cancelled orders
  // count like normal orders for pay (order price, flat and manual
  // bonuses, day totals); default false. v27.41: the DISTANCE bonus
  // is NOT gated by this setting — completed, returned and cancelled
  // orders always earn it alike (see buildWeeklyReport).
  // --- Religious reminders: ALWAYS ON, cannot be turned off ---
  // Additive fields 57-62: old rows read the defaults below, so no
  // migration. They mirror ReligiousReminderSettings
  // (lib/features/reminders/religious_reminders.dart); the content
  // type is stored as the enum index (4 = all, the model default).
  // Field 57 (enabled) and field 62 (pause deadline) are kept only
  // for schema compatibility with old rows/backups: every read,
  // write and consumer normalizes them to enabled / not paused
  // (see normalizeReligiousRemindersAlwaysOn), so a stored
  // off/paused value from an older build can never silence them.
  // Only the interval (30/60/120), content, sound and vibration
  // are user choices.
  @HiveField(57)
  bool religiousRemindersEnabled;
  @HiveField(58)
  int religiousReminderIntervalMinutes; // 30, 60 or 120
  @HiveField(59)
  int religiousReminderContentType; // ReminderContentType index
  @HiveField(60)
  bool religiousReminderSound;
  @HiveField(61)
  bool religiousReminderVibration;
  @HiveField(62)
  int religiousReminderPausedUntilMillis; // 0 = not paused
  @HiveField(63)
  String religiousReminderLastShownId; // '' = none yet
  @HiveField(64)
  int religiousReminderLastShownAtMillis; // 0 = none yet

  /// True once a mart location has been learned and saved.
  bool get hasMart => martLat != null && martLng != null;

  /// The only religious-reminder intervals the user can pick.
  /// Anything else stored by an older build (notably 0, the old
  /// "off" interval) resolves to the 60-minute default — there is
  /// no off interval anymore.
  static int effectiveReligiousIntervalMinutes(int minutes) =>
      (minutes == 30 || minutes == 60 || minutes == 120) ? minutes : 60;

  int get effectiveReligiousReminderIntervalMinutes =>
      effectiveReligiousIntervalMinutes(religiousReminderIntervalMinutes);

  /// Always-on invariant, applied at every settings write/read
  /// seam: religious reminders are enabled, never paused, and on
  /// a real interval. Mutates in place and returns this.
  UserSettings normalizeReligiousRemindersAlwaysOn() {
    religiousRemindersEnabled = true;
    religiousReminderIntervalMinutes =
        effectiveReligiousReminderIntervalMinutes;
    religiousReminderPausedUntilMillis = 0;
    return this;
  }

  /// The editable tiers in display order (tier 1, 2, 3). The pure
  /// resolver is order-agnostic, so edited thresholds never need
  /// re-sorting here.
  List<DistanceBonusTier> get distanceBonusTiers => [
        DistanceBonusTier(
            fromKm: distanceBonusTier1Km, bonusEgp: distanceBonusTier1Egp),
        DistanceBonusTier(
            fromKm: distanceBonusTier2Km, bonusEgp: distanceBonusTier2Egp),
        DistanceBonusTier(
            fromKm: distanceBonusTier3Km, bonusEgp: distanceBonusTier3Egp),
      ];

  // --- v27.17 bonus periods (decoded views of the JSON fields) ---
  // The stored JSON may still be v27.16 date-based; the decoders
  // convert it honestly to instants on read (see bonus_periods.dart).
  List<FlatBonusPeriod> get flatBonusPeriods =>
      decodeFlatPeriods(flatBonusPeriodsJson);
  set flatBonusPeriods(List<FlatBonusPeriod> v) =>
      flatBonusPeriodsJson = encodeFlatPeriods(v);

  List<DistanceBonusPeriod> get distanceBonusPeriods =>
      decodeDistancePeriods(distanceBonusPeriodsJson);
  set distanceBonusPeriods(List<DistanceBonusPeriod> v) =>
      distanceBonusPeriodsJson = encodeDistancePeriods(v);

  /// Per-order time pricing (v27.40): the price windows. An empty
  /// stored list means Mohamed's defaults (08:00–20:00 = 61,
  /// 20:00–08:00 = 81) — the editor always writes at least one
  /// period, so empty only ever means "never edited".
  List<OrderPricePeriod> get orderPricePeriods => orderPricePeriodsJson.isEmpty
      ? defaultOrderPricePeriods()
      : decodeOrderPricePeriods(orderPricePeriodsJson);
  set orderPricePeriods(List<OrderPricePeriod> v) =>
      orderPricePeriodsJson = encodeOrderPricePeriods(v);

  /// The order price for an order picked up at [instantMillis] in
  /// per-order pricing mode (v27.41: callers pass
  /// OrderEntry.priceInstantMillis — pickup time, falling back to
  /// creation), or null when no period covers that moment (cannot
  /// happen with the defaults, which cover the whole day; a custom
  /// set with a gap pays 0 for that moment).
  double? orderPriceAt(int instantMillis) =>
      resolveOrderPriceAt(orderPricePeriods, instantMillis);

  /// Flat amount active at an order's own CREATION instant (0
  /// before the first set and after a deletion closed the last
  /// period). Same-day orders on either side of a set/change/
  /// delete resolve differently — that is the v27.17 rule.
  double flatBonusAt(int instantMillis) =>
      resolveFlatBonusAt(flatBonusPeriods, instantMillis);

  /// Distance period active at an order's own creation instant,
  /// or null.
  DistanceBonusPeriod? distancePeriodAt(int instantMillis) =>
      resolveDistancePeriodAt(distanceBonusPeriods, instantMillis);

  /// Whether the distance bonus is effective for one order: a
  /// period must cover the order's creation instant AND the
  /// override for the order's calendar week (from [orderDateKey])
  /// must not turn it off. An override of ON can never resurrect
  /// a bonus for an order outside every period.
  bool distanceBonusEnabledForOrder(int instantMillis, String orderDateKey) {
    if (distancePeriodAt(instantMillis) == null) return false;
    final weekKey = WeekCalendar.dateKey(
        WeekCalendar.weekStart(WeekCalendar.parseDateKey(orderDateKey)));
    return distanceBonusWeekOverrides[weekKey] ?? true;
  }

  /// Effective distance-bonus flag for a week (report screen switch
  /// + WeeklyReport flag): true when the week overlaps at least
  /// one distance period and its override (when stored) is not
  /// OFF. An override ON outside every period resolves to OFF,
  /// never resurrecting a bonus for a week the bonus was never
  /// active in.
  bool distanceBonusEnabledForWeek(String weekStartKey) {
    if (distanceBonusWeekOverrides[weekStartKey] == false) return false;
    return hasDistancePeriodInWeek(weekStartKey);
  }

  /// True when any distance period overlaps any instant of the
  /// week starting [weekStartKey] — the report screen's per-week
  /// switch is only enabled for such weeks (otherwise it would be
  /// a dead control: flipping it could never change any salary).
  bool hasDistancePeriodInWeek(String weekStartKey) =>
      hasDistancePeriodInWeekFor(distanceBonusPeriods, weekStartKey);

  /// v27.17: set/change/delete the flat bonus, effective at
  /// instant [atMillis] (the moment the user taps, NOT the
  /// calendar date). Setting an amount opens a period from that
  /// instant; changing it closes every open period AT that instant
  /// and opens a new one; setting 0/empty (delete) closes every
  /// open period at that instant and opens nothing. Orders created
  /// before the instant keep their old value (or 0), orders
  /// created at/after it get the new value (or 0) — even within
  /// the same day, even minutes apart. A period that opened at
  /// exactly this instant is mutated/removed in place instead, so
  /// no zero-length period is stored. Also keeps the legacy
  /// current-value field in sync for display (salary math NEVER
  /// reads it anymore).
  void applyFlatBonus(double amount, int atMillis) {
    flatOrderBonusEgp = amount < 0 ? 0 : amount;
    final periods = flatBonusPeriods;
    var changed = false;
    for (var i = 0; i < periods.length; i++) {
      if (!periods[i].isOpen) continue;
      if (periods[i].startMillis == atMillis) {
        if (amount <= 0) {
          periods.removeAt(i);
          i--;
        } else {
          periods[i] = FlatBonusPeriod(
              startMillis: periods[i].startMillis,
              endMillis: null,
              amount: amount);
        }
      } else {
        periods[i] = periods[i].closedAt(atMillis);
      }
      changed = true;
    }
    if (amount > 0 &&
        !periods.any((p) => p.isOpen && p.startMillis == atMillis)) {
      periods.add(FlatBonusPeriod(
          startMillis: atMillis, endMillis: null, amount: amount));
      changed = true;
    }
    if (changed) flatBonusPeriods = periods;
  }

  /// v27.17: enable/disable the distance bonus, effective at
  /// instant [atMillis]. Enabling opens a period from that instant
  /// with the current tiers; disabling closes every open period
  /// at that instant (a period opened at exactly this instant is
  /// removed instead). Enabling while a period is already open is
  /// a no-op (the bonus was already being calculated).
  void applyDistanceToggle(bool enabled, int atMillis) {
    distanceBonusEnabled = enabled;
    final periods = distanceBonusPeriods;
    if (!enabled) {
      var changed = false;
      for (var i = 0; i < periods.length; i++) {
        if (!periods[i].isOpen) continue;
        if (periods[i].startMillis == atMillis) {
          periods.removeAt(i);
          i--;
        } else {
          periods[i] = periods[i].closedAt(atMillis);
        }
        changed = true;
      }
      if (changed) distanceBonusPeriods = periods;
      return;
    }
    if (!periods.any((p) => p.isOpen)) {
      periods.add(DistanceBonusPeriod(
          startMillis: atMillis, endMillis: null, tiers: distanceBonusTiers));
      distanceBonusPeriods = periods;
    }
  }

  /// v27.17: edit the distance tiers, effective at instant
  /// [atMillis]. The legacy tier fields are always updated (they
  /// are the editable presets). A new period with the new tiers
  /// starts at the edit instant ONLY when a period is currently
  /// open — editing tiers while the bonus is off must not silently
  /// create a period (and therefore must not start calculating a
  /// bonus the user never enabled). A period opened at exactly
  /// this instant is mutated in place; otherwise open periods
  /// close at this instant and one new period opens.
  void applyDistanceTiers(List<DistanceBonusTier> tiers, int atMillis) {
    if (tiers.length == 3) {
      distanceBonusTier1Km = tiers[0].fromKm;
      distanceBonusTier1Egp = tiers[0].bonusEgp;
      distanceBonusTier2Km = tiers[1].fromKm;
      distanceBonusTier2Egp = tiers[1].bonusEgp;
      distanceBonusTier3Km = tiers[2].fromKm;
      distanceBonusTier3Egp = tiers[2].bonusEgp;
    }
    final periods = distanceBonusPeriods;
    final openIndices = [
      for (var i = 0; i < periods.length; i++)
        if (periods[i].isOpen) i,
    ];
    if (openIndices.isEmpty) return;
    final sameInstant =
        openIndices.where((i) => periods[i].startMillis == atMillis);
    if (sameInstant.isNotEmpty) {
      for (final i in sameInstant) {
        periods[i] = DistanceBonusPeriod(
            startMillis: periods[i].startMillis, endMillis: null, tiers: tiers);
      }
    } else {
      for (final i in openIndices) {
        periods[i] = periods[i].closedAt(atMillis);
      }
      periods.add(DistanceBonusPeriod(
          startMillis: atMillis, endMillis: null, tiers: tiers));
    }
    distanceBonusPeriods = periods;
  }

  /// One-time migration for settings stored before periods existed
  /// (v27.16 rule, kept verbatim except the instant form). A
  /// pre-existing single value has NO stored start instant, so no
  /// retroactive instant is invented: an active value becomes a
  /// period starting at [migrationInstantMillis] (first run after
  /// the update), so past orders stop getting it retroactively.
  /// An already-zero/off value creates no period. Weeks already
  /// carrying a per-week override of ON additionally get a
  /// week-scoped period covering exactly that week (Sunday
  /// start-of-day through the next Sunday's start-of-day, local
  /// constructor arithmetic), so their stored meaning is preserved
  /// rather than erased by the no-resurrection rule; overrides of
  /// OFF need no period. Idempotent via [bonusPeriodsMigrated].
  /// NOTE: this does NOT migrate v27.16 date periods — those are
  /// converted honestly by the JSON decoders on read.
  void migrateLegacyBonusPeriods(int migrationInstantMillis) {
    if (bonusPeriodsMigrated) return;
    bonusPeriodsMigrated = true;
    if (flatOrderBonusEgp > 0 && flatBonusPeriods.isEmpty) {
      flatBonusPeriods = [
        FlatBonusPeriod(
            startMillis: migrationInstantMillis,
            endMillis: null,
            amount: flatOrderBonusEgp),
      ];
    }
    if (distanceBonusPeriods.isEmpty) {
      final periods = <DistanceBonusPeriod>[];
      if (distanceBonusEnabled) {
        periods.add(DistanceBonusPeriod(
            startMillis: migrationInstantMillis,
            endMillis: null,
            tiers: distanceBonusTiers));
      }
      // Preserve week-scoped ON overrides exactly: a period covering
      // just that week (Sunday start-of-day .. next Sunday
      // start-of-day, constructor arithmetic).
      for (final entry in distanceBonusWeekOverrides.entries) {
        if (entry.value != true) continue;
        final start = WeekCalendar.parseDateKey(entry.key);
        periods.add(DistanceBonusPeriod(
          startMillis: startOfDayMillis(entry.key),
          endMillis: startOfDayMillis(
              WeekCalendar.dateKey(WeekCalendar.addDays(start, 7))),
          tiers: distanceBonusTiers,
        ));
      }
      if (periods.isNotEmpty) distanceBonusPeriods = periods;
    }
  }

  UserSettings({
    this.displayName = '',
    this.languageCode = 'ar',
    this.themeMode = 0,
    this.dailyReminderHour = 21,
    this.dailyReminderMinute = 0,
    this.dailyReminderEnabled = true,
    this.scheduleReminderHour = 10,
    this.scheduleReminderMinute = 0,
    this.scheduleReminderEnabled = true,
    this.reportReminderHour = 20,
    this.reportReminderMinute = 0,
    this.reportReminderEnabled = true,
    this.followUpReminderHour = 22,
    this.followUpReminderMinute = 30,
    this.followUpReminderEnabled = false,
    this.weeklyOrderGoal,
    this.weeklyWorkHoursGoal,
    this.defaultBreakDurationMinutes = 30,
    this.notificationsEnabled = true,
    this.onboardingDone = false,
    this.themePreset = 0,
    this.orderPrice,
    this.dailyFixedPay,
    this.photoPath = '',
    List<String>? readNotificationIds,
    List<String>? dismissedNotificationIds,
    this.registered = false,
    this.autoNavMode = 1,
    this.shiftEndReminderEnabled = false,
    this.developerModeUnlocked = false,
    this.distanceBonusEnabled = false,
    this.distanceBonusTier1Km = 12,
    this.distanceBonusTier1Egp = 5,
    this.distanceBonusTier2Km = 15,
    this.distanceBonusTier2Egp = 10,
    this.distanceBonusTier3Km = 20,
    this.distanceBonusTier3Egp = 17,
    Map<String, bool>? distanceBonusWeekOverrides,
    this.flatOrderBonusEgp = 0,
    this.martLat,
    this.martLng,
    this.martObservationCount = 0,
    this.martCandidateLat,
    this.martCandidateLng,
    this.martCandidateCount = 0,
    this.martManual = false,
    this.timeFormat = 0,
    String? flatBonusPeriodsJson,
    String? distanceBonusPeriodsJson,
    this.bonusPeriodsMigrated = false,
    this.appLockEnabled = false,
    this.cloudMigratedUid,
    this.lastOldWeekPurgeMillis = 0,
    this.perOrderPricingEnabled = false,
    String? orderPricePeriodsJson,
    this.countReturnedAsNormal = false,
    this.religiousRemindersEnabled = true,
    this.religiousReminderIntervalMinutes = 60,
    this.religiousReminderContentType = 4,
    this.religiousReminderSound = false,
    this.religiousReminderVibration = false,
    this.religiousReminderPausedUntilMillis = 0,
    this.religiousReminderLastShownId = '',
    this.religiousReminderLastShownAtMillis = 0,
  })  : flatBonusPeriodsJson = flatBonusPeriodsJson ?? '',
        distanceBonusPeriodsJson = distanceBonusPeriodsJson ?? '',
        orderPricePeriodsJson = orderPricePeriodsJson ?? '',
        readNotificationIds = readNotificationIds ?? [],
        dismissedNotificationIds = dismissedNotificationIds ?? [],
        distanceBonusWeekOverrides = distanceBonusWeekOverrides ?? {};

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'languageCode': languageCode,
        'themeMode': themeMode,
        'dailyReminderHour': dailyReminderHour,
        'dailyReminderMinute': dailyReminderMinute,
        'dailyReminderEnabled': dailyReminderEnabled,
        'scheduleReminderHour': scheduleReminderHour,
        'scheduleReminderMinute': scheduleReminderMinute,
        'scheduleReminderEnabled': scheduleReminderEnabled,
        'reportReminderHour': reportReminderHour,
        'reportReminderMinute': reportReminderMinute,
        'reportReminderEnabled': reportReminderEnabled,
        'followUpReminderHour': followUpReminderHour,
        'followUpReminderMinute': followUpReminderMinute,
        'followUpReminderEnabled': followUpReminderEnabled,
        'weeklyOrderGoal': weeklyOrderGoal,
        'weeklyWorkHoursGoal': weeklyWorkHoursGoal,
        'defaultBreakDurationMinutes': defaultBreakDurationMinutes,
        'notificationsEnabled': notificationsEnabled,
        'onboardingDone': onboardingDone,
        'themePreset': themePreset,
        'orderPrice': orderPrice,
        'dailyFixedPay': dailyFixedPay,
        'photoPath': photoPath,
        'readNotificationIds': readNotificationIds,
        'dismissedNotificationIds': dismissedNotificationIds,
        'registered': registered,
        'autoNavMode': autoNavMode,
        'shiftEndReminderEnabled': shiftEndReminderEnabled,
        'developerModeUnlocked': developerModeUnlocked,
        'distanceBonusEnabled': distanceBonusEnabled,
        'distanceBonusTier1Km': distanceBonusTier1Km,
        'distanceBonusTier1Egp': distanceBonusTier1Egp,
        'distanceBonusTier2Km': distanceBonusTier2Km,
        'distanceBonusTier2Egp': distanceBonusTier2Egp,
        'distanceBonusTier3Km': distanceBonusTier3Km,
        'distanceBonusTier3Egp': distanceBonusTier3Egp,
        'distanceBonusWeekOverrides': distanceBonusWeekOverrides,
        'flatOrderBonusEgp': flatOrderBonusEgp,
        'martLat': martLat,
        'martLng': martLng,
        'martObservationCount': martObservationCount,
        'martCandidateLat': martCandidateLat,
        'martCandidateLng': martCandidateLng,
        'martCandidateCount': martCandidateCount,
        'martManual': martManual,
        'timeFormat': timeFormat,
        'flatBonusPeriodsJson': flatBonusPeriodsJson,
        'distanceBonusPeriodsJson': distanceBonusPeriodsJson,
        'bonusPeriodsMigrated': bonusPeriodsMigrated,
        'appLockEnabled': appLockEnabled,
        'cloudMigratedUid': cloudMigratedUid,
        'lastOldWeekPurgeMillis': lastOldWeekPurgeMillis,
        'perOrderPricingEnabled': perOrderPricingEnabled,
        'orderPricePeriodsJson': orderPricePeriodsJson,
        'countReturnedAsNormal': countReturnedAsNormal,
        // Always on: never serialize an off/paused state, even if
        // a caller set the legacy fields directly.
        'religiousRemindersEnabled': true,
        'religiousReminderIntervalMinutes':
            effectiveReligiousReminderIntervalMinutes,
        'religiousReminderContentType': religiousReminderContentType,
        'religiousReminderSound': religiousReminderSound,
        'religiousReminderVibration': religiousReminderVibration,
        'religiousReminderPausedUntilMillis': 0,
        'religiousReminderLastShownId': religiousReminderLastShownId,
        'religiousReminderLastShownAtMillis':
            religiousReminderLastShownAtMillis,
        'schemaVersion': kSchemaVersion,
      };

  static UserSettings fromJson(Map<String, dynamic> json) => UserSettings(
        displayName: (json['displayName'] as String?) ?? '',
        languageCode: (json['languageCode'] as String?) ?? 'ar',
        themeMode: (json['themeMode'] as num?)?.toInt() ?? 0,
        dailyReminderHour: (json['dailyReminderHour'] as num?)?.toInt() ?? 21,
        dailyReminderMinute:
            (json['dailyReminderMinute'] as num?)?.toInt() ?? 0,
        dailyReminderEnabled: (json['dailyReminderEnabled'] as bool?) ?? true,
        scheduleReminderHour:
            (json['scheduleReminderHour'] as num?)?.toInt() ?? 10,
        scheduleReminderMinute:
            (json['scheduleReminderMinute'] as num?)?.toInt() ?? 0,
        scheduleReminderEnabled:
            (json['scheduleReminderEnabled'] as bool?) ?? true,
        reportReminderHour: (json['reportReminderHour'] as num?)?.toInt() ?? 20,
        reportReminderMinute:
            (json['reportReminderMinute'] as num?)?.toInt() ?? 0,
        reportReminderEnabled: (json['reportReminderEnabled'] as bool?) ?? true,
        followUpReminderHour:
            (json['followUpReminderHour'] as num?)?.toInt() ?? 22,
        followUpReminderMinute:
            (json['followUpReminderMinute'] as num?)?.toInt() ?? 30,
        followUpReminderEnabled:
            (json['followUpReminderEnabled'] as bool?) ?? false,
        weeklyOrderGoal: (json['weeklyOrderGoal'] as num?)?.toInt(),
        weeklyWorkHoursGoal: (json['weeklyWorkHoursGoal'] as num?)?.toDouble(),
        defaultBreakDurationMinutes:
            (json['defaultBreakDurationMinutes'] as num?)?.toInt() ?? 30,
        notificationsEnabled: (json['notificationsEnabled'] as bool?) ?? true,
        onboardingDone: (json['onboardingDone'] as bool?) ?? false,
        themePreset: (json['themePreset'] as num?)?.toInt() ?? 0,
        orderPrice: (json['orderPrice'] as num?)?.toDouble(),
        dailyFixedPay: (json['dailyFixedPay'] as num?)?.toDouble(),
        photoPath: (json['photoPath'] as String?) ?? '',
        readNotificationIds:
            (json['readNotificationIds'] as List?)?.cast<String>() ?? [],
        dismissedNotificationIds:
            (json['dismissedNotificationIds'] as List?)?.cast<String>() ?? [],
        registered: (json['registered'] as bool?) ?? false,
        autoNavMode: (json['autoNavMode'] as num?)?.toInt() ?? 1,
        shiftEndReminderEnabled:
            (json['shiftEndReminderEnabled'] as bool?) ?? false,
        developerModeUnlocked:
            (json['developerModeUnlocked'] as bool?) ?? false,
        distanceBonusEnabled: (json['distanceBonusEnabled'] as bool?) ?? false,
        distanceBonusTier1Km:
            (json['distanceBonusTier1Km'] as num?)?.toDouble() ?? 12,
        distanceBonusTier1Egp:
            (json['distanceBonusTier1Egp'] as num?)?.toDouble() ?? 5,
        distanceBonusTier2Km:
            (json['distanceBonusTier2Km'] as num?)?.toDouble() ?? 15,
        distanceBonusTier2Egp:
            (json['distanceBonusTier2Egp'] as num?)?.toDouble() ?? 10,
        distanceBonusTier3Km:
            (json['distanceBonusTier3Km'] as num?)?.toDouble() ?? 20,
        distanceBonusTier3Egp:
            (json['distanceBonusTier3Egp'] as num?)?.toDouble() ?? 17,
        distanceBonusWeekOverrides: (json['distanceBonusWeekOverrides'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), v as bool)) ??
            {},
        flatOrderBonusEgp: (json['flatOrderBonusEgp'] as num?)?.toDouble() ?? 0,
        martLat: (json['martLat'] as num?)?.toDouble(),
        martLng: (json['martLng'] as num?)?.toDouble(),
        martObservationCount:
            (json['martObservationCount'] as num?)?.toInt() ?? 0,
        martCandidateLat: (json['martCandidateLat'] as num?)?.toDouble(),
        martCandidateLng: (json['martCandidateLng'] as num?)?.toDouble(),
        martCandidateCount: (json['martCandidateCount'] as num?)?.toInt() ?? 0,
        martManual: (json['martManual'] as bool?) ?? false,
        timeFormat: (json['timeFormat'] as num?)?.toInt() ?? 0,
        flatBonusPeriodsJson: (json['flatBonusPeriodsJson'] as String?) ?? '',
        distanceBonusPeriodsJson:
            (json['distanceBonusPeriodsJson'] as String?) ?? '',
        bonusPeriodsMigrated: (json['bonusPeriodsMigrated'] as bool?) ?? false,
        appLockEnabled: (json['appLockEnabled'] as bool?) ?? false,
        cloudMigratedUid: json['cloudMigratedUid'] as String?,
        lastOldWeekPurgeMillis:
            (json['lastOldWeekPurgeMillis'] as num?)?.toInt() ?? 0,
        perOrderPricingEnabled:
            (json['perOrderPricingEnabled'] as bool?) ?? false,
        orderPricePeriodsJson: (json['orderPricePeriodsJson'] as String?) ?? '',
        countReturnedAsNormal:
            (json['countReturnedAsNormal'] as bool?) ?? false,
        // Always on: a backup's stored off value is ignored.
        religiousRemindersEnabled: true,
        religiousReminderIntervalMinutes: effectiveReligiousIntervalMinutes(
            (json['religiousReminderIntervalMinutes'] as num?)?.toInt() ?? 60),
        religiousReminderContentType:
            (json['religiousReminderContentType'] as num?)?.toInt() ?? 4,
        religiousReminderSound:
            (json['religiousReminderSound'] as bool?) ?? false,
        religiousReminderVibration:
            (json['religiousReminderVibration'] as bool?) ?? false,
        // Always on: a stored pause deadline is ignored.
        religiousReminderPausedUntilMillis: 0,
        religiousReminderLastShownId:
            (json['religiousReminderLastShownId'] as String?) ?? '',
        religiousReminderLastShownAtMillis:
            (json['religiousReminderLastShownAtMillis'] as num?)?.toInt() ?? 0,
      );
}

class UserSettingsAdapter extends TypeAdapter<UserSettings> {
  @override
  final int typeId = 0;

  @override
  UserSettings read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return UserSettings(
      displayName: (fields[0] as String?) ?? '',
      languageCode: (fields[1] as String?) ?? 'ar',
      themeMode: (fields[2] as int?) ?? 0,
      dailyReminderHour: (fields[3] as int?) ?? 21,
      dailyReminderMinute: (fields[4] as int?) ?? 0,
      dailyReminderEnabled: (fields[5] as bool?) ?? true,
      scheduleReminderHour: (fields[6] as int?) ?? 10,
      scheduleReminderMinute: (fields[7] as int?) ?? 0,
      scheduleReminderEnabled: (fields[8] as bool?) ?? true,
      reportReminderHour: (fields[9] as int?) ?? 20,
      reportReminderMinute: (fields[10] as int?) ?? 0,
      reportReminderEnabled: (fields[11] as bool?) ?? true,
      followUpReminderHour: (fields[12] as int?) ?? 22,
      followUpReminderMinute: (fields[13] as int?) ?? 30,
      followUpReminderEnabled: (fields[14] as bool?) ?? false,
      weeklyOrderGoal: fields[15] as int?,
      weeklyWorkHoursGoal: (fields[16] as num?)?.toDouble(),
      defaultBreakDurationMinutes: (fields[17] as int?) ?? 30,
      notificationsEnabled: (fields[18] as bool?) ?? true,
      onboardingDone: (fields[19] as bool?) ?? false,
      themePreset: (fields[20] as int?) ?? 0,
      orderPrice: (fields[21] as num?)?.toDouble(),
      dailyFixedPay: (fields[22] as num?)?.toDouble(),
      photoPath: (fields[23] as String?) ?? '',
      readNotificationIds: (fields[24] as List?)?.cast<String>() ?? [],
      dismissedNotificationIds: (fields[25] as List?)?.cast<String>() ?? [],
      registered: (fields[26] as bool?) ?? false,
      autoNavMode: (fields[27] as int?) ?? 1,
      shiftEndReminderEnabled: (fields[28] as bool?) ?? false,
      developerModeUnlocked: (fields[29] as bool?) ?? false,
      distanceBonusEnabled: (fields[30] as bool?) ?? false,
      distanceBonusTier1Km: (fields[31] as num?)?.toDouble() ?? 12,
      distanceBonusTier1Egp: (fields[32] as num?)?.toDouble() ?? 5,
      distanceBonusTier2Km: (fields[33] as num?)?.toDouble() ?? 15,
      distanceBonusTier2Egp: (fields[34] as num?)?.toDouble() ?? 10,
      distanceBonusTier3Km: (fields[35] as num?)?.toDouble() ?? 20,
      distanceBonusTier3Egp: (fields[36] as num?)?.toDouble() ?? 17,
      distanceBonusWeekOverrides:
          (fields[37] as Map?)?.cast<String, bool>() ?? {},
      flatOrderBonusEgp: (fields[38] as num?)?.toDouble() ?? 0,
      martLat: (fields[39] as num?)?.toDouble(),
      martLng: (fields[40] as num?)?.toDouble(),
      martObservationCount: (fields[41] as int?) ?? 0,
      martCandidateLat: (fields[42] as num?)?.toDouble(),
      martCandidateLng: (fields[43] as num?)?.toDouble(),
      martCandidateCount: (fields[44] as int?) ?? 0,
      martManual: (fields[45] as bool?) ?? false,
      timeFormat: (fields[46] as int?) ?? 0,
      flatBonusPeriodsJson: (fields[47] as String?) ?? '',
      distanceBonusPeriodsJson: (fields[48] as String?) ?? '',
      bonusPeriodsMigrated: (fields[49] as bool?) ?? false,
      appLockEnabled: (fields[50] as bool?) ?? false,
      cloudMigratedUid: fields[52] as String?,
      lastOldWeekPurgeMillis: (fields[53] as num?)?.toInt() ?? 0,
      perOrderPricingEnabled: (fields[54] as bool?) ?? false,
      orderPricePeriodsJson: (fields[55] as String?) ?? '',
      countReturnedAsNormal: (fields[56] as bool?) ?? false,
      // Always on: old rows stored off / interval 0 / paused;
      // they read back enabled on a real interval, never paused.
      religiousRemindersEnabled: true,
      religiousReminderIntervalMinutes:
          UserSettings.effectiveReligiousIntervalMinutes(
              (fields[58] as int?) ?? 60),
      religiousReminderContentType: (fields[59] as int?) ?? 4,
      religiousReminderSound: (fields[60] as bool?) ?? false,
      religiousReminderVibration: (fields[61] as bool?) ?? false,
      religiousReminderPausedUntilMillis: 0,
      religiousReminderLastShownId: (fields[63] as String?) ?? '',
      religiousReminderLastShownAtMillis: (fields[64] as int?) ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, UserSettings obj) {
    writer
      ..writeByte(64)
      ..writeByte(0)
      ..write(obj.displayName)
      ..writeByte(1)
      ..write(obj.languageCode)
      ..writeByte(2)
      ..write(obj.themeMode)
      ..writeByte(3)
      ..write(obj.dailyReminderHour)
      ..writeByte(4)
      ..write(obj.dailyReminderMinute)
      ..writeByte(5)
      ..write(obj.dailyReminderEnabled)
      ..writeByte(6)
      ..write(obj.scheduleReminderHour)
      ..writeByte(7)
      ..write(obj.scheduleReminderMinute)
      ..writeByte(8)
      ..write(obj.scheduleReminderEnabled)
      ..writeByte(9)
      ..write(obj.reportReminderHour)
      ..writeByte(10)
      ..write(obj.reportReminderMinute)
      ..writeByte(11)
      ..write(obj.reportReminderEnabled)
      ..writeByte(12)
      ..write(obj.followUpReminderHour)
      ..writeByte(13)
      ..write(obj.followUpReminderMinute)
      ..writeByte(14)
      ..write(obj.followUpReminderEnabled)
      ..writeByte(15)
      ..write(obj.weeklyOrderGoal)
      ..writeByte(16)
      ..write(obj.weeklyWorkHoursGoal)
      ..writeByte(17)
      ..write(obj.defaultBreakDurationMinutes)
      ..writeByte(18)
      ..write(obj.notificationsEnabled)
      ..writeByte(19)
      ..write(obj.onboardingDone)
      ..writeByte(20)
      ..write(obj.themePreset)
      ..writeByte(21)
      ..write(obj.orderPrice)
      ..writeByte(22)
      ..write(obj.dailyFixedPay)
      ..writeByte(23)
      ..write(obj.photoPath)
      ..writeByte(24)
      ..write(obj.readNotificationIds)
      ..writeByte(25)
      ..write(obj.dismissedNotificationIds)
      ..writeByte(26)
      ..write(obj.registered)
      ..writeByte(27)
      ..write(obj.autoNavMode)
      ..writeByte(28)
      ..write(obj.shiftEndReminderEnabled)
      ..writeByte(29)
      ..write(obj.developerModeUnlocked)
      ..writeByte(30)
      ..write(obj.distanceBonusEnabled)
      ..writeByte(31)
      ..write(obj.distanceBonusTier1Km)
      ..writeByte(32)
      ..write(obj.distanceBonusTier1Egp)
      ..writeByte(33)
      ..write(obj.distanceBonusTier2Km)
      ..writeByte(34)
      ..write(obj.distanceBonusTier2Egp)
      ..writeByte(35)
      ..write(obj.distanceBonusTier3Km)
      ..writeByte(36)
      ..write(obj.distanceBonusTier3Egp)
      ..writeByte(37)
      ..write(obj.distanceBonusWeekOverrides)
      ..writeByte(38)
      ..write(obj.flatOrderBonusEgp)
      ..writeByte(39)
      ..write(obj.martLat)
      ..writeByte(40)
      ..write(obj.martLng)
      ..writeByte(41)
      ..write(obj.martObservationCount)
      ..writeByte(42)
      ..write(obj.martCandidateLat)
      ..writeByte(43)
      ..write(obj.martCandidateLng)
      ..writeByte(44)
      ..write(obj.martCandidateCount)
      ..writeByte(45)
      ..write(obj.martManual)
      ..writeByte(46)
      ..write(obj.timeFormat)
      ..writeByte(47)
      ..write(obj.flatBonusPeriodsJson)
      ..writeByte(48)
      ..write(obj.distanceBonusPeriodsJson)
      ..writeByte(49)
      ..write(obj.bonusPeriodsMigrated)
      ..writeByte(50)
      ..write(obj.appLockEnabled)
      ..writeByte(52)
      ..write(obj.cloudMigratedUid)
      ..writeByte(53)
      ..write(obj.lastOldWeekPurgeMillis)
      ..writeByte(54)
      ..write(obj.perOrderPricingEnabled)
      ..writeByte(55)
      ..write(obj.orderPricePeriodsJson)
      ..writeByte(56)
      ..write(obj.countReturnedAsNormal)
      ..writeByte(57)
      ..write(true) // always on — never persist an off state
      ..writeByte(58)
      ..write(obj.effectiveReligiousReminderIntervalMinutes)
      ..writeByte(59)
      ..write(obj.religiousReminderContentType)
      ..writeByte(60)
      ..write(obj.religiousReminderSound)
      ..writeByte(61)
      ..write(obj.religiousReminderVibration)
      ..writeByte(62)
      ..write(0) // never persist a pause — always on
      ..writeByte(63)
      ..write(obj.religiousReminderLastShownId)
      ..writeByte(64)
      ..write(obj.religiousReminderLastShownAtMillis);
  }
}

// ---------------------------------------------------------------------------
// DailySchedule (typeId 1)
// ---------------------------------------------------------------------------

@HiveType(typeId: 1)
class DailySchedule extends HiveObject {
  @HiveField(0)
  String dateKey; // yyyy-MM-dd
  @HiveField(1)
  bool isWorkingDay;
  @HiveField(2)
  int startMinutes; // minutes since midnight
  @HiveField(3)
  int endMinutes; // minutes since midnight (<= start => overnight)
  @HiveField(4)
  int breakDurationMinutes;
  @HiveField(5)
  String notes;
  // --- Per-hour break blocks (v27.12) ---
  @HiveField(6)
  List<int> breakHourStarts; // extended start-minutes of break blocks
  // (see hour_blocks.dart). Empty for old records: their legacy
  // breakDurationMinutes keeps applying exactly as before.
  // --- Per-hour DELETED blocks (v27.19) ---
  // v27.19: Delete is finally a real deletion, not a break. A middle
  // hour removed with swipe-left lives here (extended start-minutes,
  // same encoding as breakHourStarts) and is skipped everywhere a
  // block list is derived (see hour_blocks.dart). Edge deletions
  // instead shrink start/end and are NOT recorded here, so the
  // range math can never double-count them. A deleted hour is
  // never a break hour: deleting a break block removes its break
  // mark and records the deletion (middle) or shrinks (edge).
  @HiveField(7)
  List<int> deletedHourStarts;

  DailySchedule({
    required this.dateKey,
    this.isWorkingDay = true,
    this.startMinutes = 9 * 60,
    this.endMinutes = 17 * 60,
    this.breakDurationMinutes = 30,
    this.notes = '',
    List<int>? breakHourStarts,
    List<int>? deletedHourStarts,
  })  : breakHourStarts = breakHourStarts ?? [],
        deletedHourStarts = deletedHourStarts ?? [];

  /// Net planned minutes for this day (0 when it is a day off).
  ///
  /// v27.19: deleted hours inside the span are subtracted (a deleted
  /// hour is no longer part of the shift), so weekly planned totals
  /// and the no-session work credit (effectiveWorkMinutes) never
  /// count them. Break blocks keep their pre-v27.19 treatment here
  /// (legacy breakDurationMinutes only); the Home block summary is
  /// what excludes break blocks, via blockNetMinutes.
  int get netPlannedMinutes {
    if (!isWorkingDay) return 0;
    var end = endMinutes;
    if (end <= startMinutes) end += 24 * 60;
    final gross = end - startMinutes;
    var deleted = 0;
    for (var s = startMinutes; s + 60 <= end; s += 60) {
      if (deletedHourStarts.contains(s)) deleted++;
    }
    return (gross - deleted * 60 - breakDurationMinutes.clamp(0, gross))
        .clamp(0, gross);
  }
}

class DailyScheduleAdapter extends TypeAdapter<DailySchedule> {
  @override
  final int typeId = 1;

  @override
  DailySchedule read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DailySchedule(
      dateKey: fields[0] as String,
      isWorkingDay: (fields[1] as bool?) ?? true,
      startMinutes: (fields[2] as int?) ?? 9 * 60,
      endMinutes: (fields[3] as int?) ?? 17 * 60,
      breakDurationMinutes: (fields[4] as int?) ?? 30,
      notes: (fields[5] as String?) ?? '',
      breakHourStarts: (fields[6] as List?)?.cast<int>() ?? [],
      deletedHourStarts: (fields[7] as List?)?.cast<int>() ?? [],
    );
  }

  @override
  void write(BinaryWriter writer, DailySchedule obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.dateKey)
      ..writeByte(1)
      ..write(obj.isWorkingDay)
      ..writeByte(2)
      ..write(obj.startMinutes)
      ..writeByte(3)
      ..write(obj.endMinutes)
      ..writeByte(4)
      ..write(obj.breakDurationMinutes)
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.breakHourStarts)
      ..writeByte(7)
      ..write(obj.deletedHourStarts);
  }
}

// ---------------------------------------------------------------------------
// WorkSchedule (typeId 2)
// ---------------------------------------------------------------------------

@HiveType(typeId: 2)
class WorkSchedule extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String weekStartKey; // Sunday yyyy-MM-dd
  @HiveField(2)
  String weekEndKey; // Saturday yyyy-MM-dd
  @HiveField(3)
  List<DailySchedule> dailySchedules;
  @HiveField(4)
  int createdAtMillis;
  @HiveField(5)
  int updatedAtMillis;

  WorkSchedule({
    required this.id,
    required this.weekStartKey,
    required this.weekEndKey,
    required this.dailySchedules,
    required this.createdAtMillis,
    required this.updatedAtMillis,
  });

  double get totalPlannedHours =>
      dailySchedules.fold<int>(0, (s, d) => s + d.netPlannedMinutes) / 60.0;
}

class WorkScheduleAdapter extends TypeAdapter<WorkSchedule> {
  @override
  final int typeId = 2;

  @override
  WorkSchedule read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return WorkSchedule(
      id: fields[0] as String,
      weekStartKey: fields[1] as String,
      weekEndKey: fields[2] as String,
      dailySchedules:
          (fields[3] as List?)?.cast<DailySchedule>() ?? <DailySchedule>[],
      createdAtMillis: (fields[4] as int?) ?? 0,
      updatedAtMillis: (fields[5] as int?) ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, WorkSchedule obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.weekStartKey)
      ..writeByte(2)
      ..write(obj.weekEndKey)
      ..writeByte(3)
      ..write(obj.dailySchedules)
      ..writeByte(4)
      ..write(obj.createdAtMillis)
      ..writeByte(5)
      ..write(obj.updatedAtMillis);
  }
}

// ---------------------------------------------------------------------------
// DailyOrderRecord (typeId 3)
// ---------------------------------------------------------------------------

@HiveType(typeId: 3)
class DailyOrderRecord extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String dateKey; // yyyy-MM-dd (unique)
  @HiveField(2)
  int completedOrders; // >= 0 ; zero is a valid recorded value
  @HiveField(3)
  String notes;
  @HiveField(4)
  bool isConfirmed;
  @HiveField(5)
  int createdAtMillis;
  @HiveField(6)
  int updatedAtMillis;
  @HiveField(7)
  List<OrderEntry> entries; // per-order details (may be empty)

  // --- v27.35 cloud-sync override (manager edits from Firestore) ---
  // When a cloud day summary newer than the local record is applied,
  // these fields hold the cloud's values and buildWeeklyReport uses
  // THEM for the day instead of the entry-derived values — so a
  // manager edit (e.g. a changed Manual bonus) actually shows up in
  // the driver's day/week views. The local entries are never
  // rewritten: the override is a display/pay layer on top of them,
  // and a newer local edit clears it (see cloud_download_apply).
  // All fields are additive (8-15) with safe defaults, so pre-v27.35
  // records read back with the override off.
  @HiveField(8)
  bool cloudOverrideApplied;
  @HiveField(9)
  int cloudUpdatedAtMillis;
  @HiveField(10)
  int cloudOrders;
  @HiveField(11)
  double cloudKm;
  @HiveField(12)
  double cloudDistanceBonus;
  @HiveField(13)
  double cloudManualBonus;
  @HiveField(14)
  double cloudFlatBonus;
  @HiveField(15)
  bool cloudEditedByManager;

  DailyOrderRecord({
    required this.id,
    required this.dateKey,
    required this.completedOrders,
    this.notes = '',
    this.isConfirmed = true,
    required this.createdAtMillis,
    required this.updatedAtMillis,
    List<OrderEntry>? entries,
    this.cloudOverrideApplied = false,
    this.cloudUpdatedAtMillis = 0,
    this.cloudOrders = 0,
    this.cloudKm = 0,
    this.cloudDistanceBonus = 0,
    this.cloudManualBonus = 0,
    this.cloudFlatBonus = 0,
    this.cloudEditedByManager = false,
  })  : entries = entries ?? [],
        assert(completedOrders >= 0, 'completedOrders cannot be negative');

  /// Total km driven going (out) across detailed entries.
  /// Prefers GPS-tracked values when available.
  double get totalKmOut =>
      entries.fold<double>(0, (s, e) => s + e.effectiveKmOut);

  /// Total km driven returning (back) across detailed entries.
  /// Prefers GPS-tracked values when available.
  double get totalKmBack =>
      entries.fold<double>(0, (s, e) => s + e.effectiveKmBack);

  /// Total km (out + back) across detailed entries.
  double get totalKm => totalKmOut + totalKmBack;
}

class DailyOrderRecordAdapter extends TypeAdapter<DailyOrderRecord> {
  @override
  final int typeId = 3;

  @override
  DailyOrderRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return DailyOrderRecord(
      id: fields[0] as String,
      dateKey: fields[1] as String,
      completedOrders: (fields[2] as int?) ?? 0,
      notes: (fields[3] as String?) ?? '',
      isConfirmed: (fields[4] as bool?) ?? true,
      createdAtMillis: (fields[5] as int?) ?? 0,
      updatedAtMillis: (fields[6] as int?) ?? 0,
      entries: (fields[7] as List?)?.cast<OrderEntry>() ?? <OrderEntry>[],
      cloudOverrideApplied: (fields[8] as bool?) ?? false,
      cloudUpdatedAtMillis: (fields[9] as int?) ?? 0,
      cloudOrders: (fields[10] as int?) ?? 0,
      cloudKm: (fields[11] as num?)?.toDouble() ?? 0,
      cloudDistanceBonus: (fields[12] as num?)?.toDouble() ?? 0,
      cloudManualBonus: (fields[13] as num?)?.toDouble() ?? 0,
      cloudFlatBonus: (fields[14] as num?)?.toDouble() ?? 0,
      cloudEditedByManager: (fields[15] as bool?) ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, DailyOrderRecord obj) {
    writer
      ..writeByte(16)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.dateKey)
      ..writeByte(2)
      ..write(obj.completedOrders)
      ..writeByte(3)
      ..write(obj.notes)
      ..writeByte(4)
      ..write(obj.isConfirmed)
      ..writeByte(5)
      ..write(obj.createdAtMillis)
      ..writeByte(6)
      ..write(obj.updatedAtMillis)
      ..writeByte(7)
      ..write(obj.entries)
      ..writeByte(8)
      ..write(obj.cloudOverrideApplied)
      ..writeByte(9)
      ..write(obj.cloudUpdatedAtMillis)
      ..writeByte(10)
      ..write(obj.cloudOrders)
      ..writeByte(11)
      ..write(obj.cloudKm)
      ..writeByte(12)
      ..write(obj.cloudDistanceBonus)
      ..writeByte(13)
      ..write(obj.cloudManualBonus)
      ..writeByte(14)
      ..write(obj.cloudFlatBonus)
      ..writeByte(15)
      ..write(obj.cloudEditedByManager);
  }
}

// ---------------------------------------------------------------------------
// OrderEntry (typeId 6): one delivery order with its driven distance.
// ---------------------------------------------------------------------------

/// A single delivery order entry: when it happened and how many kilometers
/// were driven going (out) and returning (back).
@HiveType(typeId: 6)
class OrderEntry extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String dateKey; // work-day yyyy-MM-dd this entry belongs to
  @HiveField(2)
  int timestampMillis; // when the order was completed (v27.17:
  // OVERWRITTEN at completion and editable from the edit sheet —
  // it is a finalization/edit time, NEVER the bonus moment)
  @HiveField(3)
  double kmOut; // km driven going (>= 0)
  @HiveField(4)
  double kmBack; // km driven returning (>= 0)
  @HiveField(5)
  String notes;
  // --- GPS-tracked delivery lifecycle (v4) ---
  @HiveField(6)
  int status; // 0=pending, 1=toCustomer, 2=toMart, 3=completed,
  // 4=returned (v27.40: completed order sent back), 5=cancelled
  // (v27.40: order cancelled after reaching the customer).
  // 6=cancelled-returning (v27.41: cancelled from 1 or 2, the
  // return trip to the mart is still running; becomes 5 — never
  // 3 — on arrival at the mart). Status 6 is NOT terminal: it is
  // excluded from pay, the counters and the distance bonus until
  // it reaches the terminal cancelled state 5.
  @HiveField(7)
  int? pickupTimeMillis; // "بدأ التوصيل" pressed
  @HiveField(8)
  int? deliveredTimeMillis; // "وصلت للعميل" pressed
  @HiveField(9)
  int? martArrivedTimeMillis; // "وصلت للمارت" pressed
  @HiveField(10)
  double gpsKmOut; // GPS-calculated outgoing km
  @HiveField(11)
  double gpsKmBack; // GPS-calculated return km
  @HiveField(12)
  int outgoingDurationSec; // outgoing trip duration
  @HiveField(13)
  int returnDurationSec; // return trip duration
  // --- GPS route polylines (v5): downsampled breadcrumb trail ---
  @HiveField(14)
  List<double> routeOutLat;
  @HiveField(15)
  List<double> routeOutLng;
  @HiveField(16)
  List<double> routeBackLat;
  @HiveField(17)
  List<double> routeBackLng;
  // --- Snapped road geometry (v6): actual street path from OSRM ---
  @HiveField(18)
  List<double> roadOutLat;
  @HiveField(19)
  List<double> roadOutLng;
  @HiveField(20)
  List<double> roadBackLat;
  @HiveField(21)
  List<double> roadBackLng;
  // --- Optional phone number (v11) ---
  @HiveField(22)
  String phone;
  // --- Count-only bulk entry (v27.1) ---
  @HiveField(23)
  bool countOnly;
  // --- Manual per-order bonus (v27.5) ---
  @HiveField(24)
  double manualBonusEgp; // plain EGP bonus on this order; 0 = none
  // --- Original creation instant (v27.17) ---
  // Set ONCE when the entry is created, never updated afterwards
  // (completion overwrites timestampMillis, edits change
  // timestampMillis — neither touches this). This is the instant
  // bonus periods resolve against: Mohamed's rule is per-order
  // moment, and the moment an order was MADE is its creation.
  // Entries stored before v27.17 read 0 and fall back to
  // timestampMillis via [bonusInstantMillis].
  @HiveField(25)
  int createdAtMillis;

  OrderEntry({
    required this.id,
    required this.dateKey,
    required this.timestampMillis,
    this.kmOut = 0,
    this.kmBack = 0,
    this.notes = '',
    this.status = 0,
    this.pickupTimeMillis,
    this.deliveredTimeMillis,
    this.martArrivedTimeMillis,
    this.gpsKmOut = 0,
    this.gpsKmBack = 0,
    this.outgoingDurationSec = 0,
    this.returnDurationSec = 0,
    this.routeOutLat = const [],
    this.routeOutLng = const [],
    this.routeBackLat = const [],
    this.routeBackLng = const [],
    this.roadOutLat = const [],
    this.roadOutLng = const [],
    this.roadBackLat = const [],
    this.roadBackLng = const [],
    this.phone = '',
    this.countOnly = false,
    this.manualBonusEgp = 0,
    this.createdAtMillis = 0,
  })  : assert(kmOut >= 0, 'kmOut cannot be negative'),
        assert(kmBack >= 0, 'kmBack cannot be negative');

  /// The instant bonus periods resolve against: the original
  /// creation instant when known, else the stored timestamp
  /// (pre-v27.17 entries only — bounded skew, see the field
  /// comment). Deliberately NOT pickupTimeMillis: a pending order
  /// has no pickup yet, count-only entries never get one, and a
  /// manually entered order's pickup is null — creation is the
  /// one instant every counted order has. Bonuses (flat, distance,
  /// manual timing) keep resolving against this instant in
  /// v27.41 — only the order PRICE moved (see [priceInstantMillis]).
  int get bonusInstantMillis =>
      createdAtMillis > 0 ? createdAtMillis : timestampMillis;

  /// v27.41: the instant the per-order PRICE resolves against —
  /// the pickup moment ("بدأ التوصيل", [pickupTimeMillis]), so an
  /// order picked up after 20:00 earns the night price even if it
  /// was created before. Orders with no recorded pickup (count-only,
  /// manual, pre-tracking) fall back to the creation instant
  /// ([bonusInstantMillis]). Used ONLY for the order price in
  /// buildWeeklyReport; bonuses are never retimed by pickup.
  int get priceInstantMillis => pickupTimeMillis ?? bonusInstantMillis;

  double get kmTotal => kmOut + kmBack;

  /// Effective outgoing km: GPS value when tracked, else manual.
  double get effectiveKmOut => gpsKmOut > 0 ? gpsKmOut : kmOut;
  double get effectiveKmBack => gpsKmBack > 0 ? gpsKmBack : kmBack;
  double get effectiveKmTotal => effectiveKmOut + effectiveKmBack;

  /// True when this leg's distance came from manual entry (GPS produced
  /// nothing). Used for the "يدوي" badge so reports distinguish GPS vs
  /// manual distances.
  bool get isManualOut => gpsKmOut == 0 && kmOut > 0;
  bool get isManualBack => gpsKmBack == 0 && kmBack > 0;
  bool get hasManualKm => isManualOut || isManualBack;

  bool get isPending => status == 0;
  bool get isToCustomer => status == 1;
  bool get isToMart => status == 2;
  bool get isCompleted => status == 3;

  /// A trip leg is live: outgoing (1), returning (2), or the
  /// cancelled order's return trip (6). Drives the live map,
  /// tracking recovery and the manual-km affordance — all three
  /// keep working while a cancelled order drives back.
  bool get isTracking => status == 1 || status == 2 || status == 6;

  /// The return leg is the live one (normal 2, or cancelled 6).
  bool get isOnReturnLeg => status == 2 || status == 6;

  /// v27.40: order was completed, then sent back. Yellow in the UI;
  /// counts in returns, never in delivered or pay (unless the
  /// count-returned-as-normal setting is on).
  bool get isReturned => status == 4;

  /// v27.40: order cancelled after reaching the customer and the
  /// return trip is FINISHED (terminal). Counts in returns like a
  /// returned order, never in delivered or pay (unless the
  /// count-returned-as-normal setting is on). Deliberately status
  /// 5 ONLY: folding 6 in here would make [isTerminal] and
  /// [countsForPay] treat a half-driven return as finished/paid.
  bool get isCancelled => status == 5;

  /// v27.41: cancelled, but the return trip to the mart is still
  /// running. Displays as cancelled (ملغي) everywhere, yet is not
  /// terminal, not counted and not paid until it becomes 5.
  bool get isCancelledReturning => status == 6;

  /// Cancelled for DISPLAY purposes (5 or 6) — status labels and
  /// headings. Never use this for pay/counter/bonus decisions;
  /// those key off [isCancelled]/[isTerminal] (terminal only).
  bool get isCancelledLike => status == 5 || status == 6;

  /// Terminal states: the trip is finished and its distance is
  /// final — completed (3), returned (4) or cancelled (5), and
  /// exactly these earn the distance bonus, always (v27.41). A
  /// still-running cancelled return trip (6) is deliberately NOT
  /// terminal, so no bonus is paid on a half-driven return leg.
  bool get isTerminal => isCompleted || isReturned || isCancelled;

  /// Counts toward the day's completedOrders total and pay: the
  /// delivery started (status 1-3) and the order was NOT later
  /// returned or cancelled. A returned/cancelled order stops
  /// counting the moment it is marked — see
  /// [DatabaseService.markOrderReturned]/[markOrderCancelled].
  /// The upper bound also keeps status 6 (cancelled-returning)
  /// out of pay until it becomes 5.
  bool get isCounted => status >= 1 && status <= 3;

  /// Number of recorded route points (outgoing + return).
  int get routePointCount => routeOutLat.length + routeBackLat.length;

  bool get hasRoute => routeOutLat.isNotEmpty || routeBackLat.isNotEmpty;

  /// Prefers the OSRM-snapped road path; falls back to raw GPS trail.
  List<double> get displayOutLat =>
      roadOutLat.isNotEmpty ? roadOutLat : routeOutLat;
  List<double> get displayOutLng =>
      roadOutLng.isNotEmpty ? roadOutLng : routeOutLng;
  List<double> get displayBackLat =>
      roadBackLat.isNotEmpty ? roadBackLat : routeBackLat;
  List<double> get displayBackLng =>
      roadBackLng.isNotEmpty ? roadBackLng : routeBackLng;

  DateTime get timestamp =>
      DateTime.fromMillisecondsSinceEpoch(timestampMillis);

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateKey': dateKey,
        'timestampMillis': timestampMillis,
        'kmOut': kmOut,
        'kmBack': kmBack,
        'notes': notes,
        'status': status,
        'pickupTimeMillis': pickupTimeMillis,
        'deliveredTimeMillis': deliveredTimeMillis,
        'martArrivedTimeMillis': martArrivedTimeMillis,
        'gpsKmOut': gpsKmOut,
        'gpsKmBack': gpsKmBack,
        'outgoingDurationSec': outgoingDurationSec,
        'returnDurationSec': returnDurationSec,
        'routeOutLat': routeOutLat,
        'routeOutLng': routeOutLng,
        'routeBackLat': routeBackLat,
        'routeBackLng': routeBackLng,
        'roadOutLat': roadOutLat,
        'roadOutLng': roadOutLng,
        'roadBackLat': roadBackLat,
        'roadBackLng': roadBackLng,
        'phone': phone,
        'countOnly': countOnly,
        'manualBonusEgp': manualBonusEgp,
        'createdAtMillis': createdAtMillis,
      };

  static OrderEntry fromJson(Map<String, dynamic> json) => OrderEntry(
        id: json['id'] as String,
        dateKey: json['dateKey'] as String,
        timestampMillis: (json['timestampMillis'] as num).toInt(),
        kmOut: (json['kmOut'] as num?)?.toDouble() ?? 0,
        kmBack: (json['kmBack'] as num?)?.toDouble() ?? 0,
        notes: (json['notes'] as String?) ?? '',
        status: (json['status'] as num?)?.toInt() ?? 0,
        pickupTimeMillis: (json['pickupTimeMillis'] as num?)?.toInt(),
        deliveredTimeMillis: (json['deliveredTimeMillis'] as num?)?.toInt(),
        martArrivedTimeMillis: (json['martArrivedTimeMillis'] as num?)?.toInt(),
        gpsKmOut: (json['gpsKmOut'] as num?)?.toDouble() ?? 0,
        gpsKmBack: (json['gpsKmBack'] as num?)?.toDouble() ?? 0,
        outgoingDurationSec:
            (json['outgoingDurationSec'] as num?)?.toInt() ?? 0,
        returnDurationSec: (json['returnDurationSec'] as num?)?.toInt() ?? 0,
        routeOutLat: (json['routeOutLat'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        routeOutLng: (json['routeOutLng'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        routeBackLat: (json['routeBackLat'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        routeBackLng: (json['routeBackLng'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        roadOutLat: (json['roadOutLat'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        roadOutLng: (json['roadOutLng'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        roadBackLat: (json['roadBackLat'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        roadBackLng: (json['roadBackLng'] as List?)
                ?.map((e) => (e as num).toDouble())
                .toList() ??
            const [],
        phone: (json['phone'] as String?) ?? '',
        countOnly: (json['countOnly'] as bool?) ?? false,
        manualBonusEgp: (json['manualBonusEgp'] as num?)?.toDouble() ?? 0,
        // v27.41: was dropped here, silently retiming every bonus
        // (and the price fallback) of a JSON round-tripped entry to
        // its completion/edit timestamp.
        createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      );
}

class OrderEntryAdapter extends TypeAdapter<OrderEntry> {
  @override
  final int typeId = 6;

  @override
  OrderEntry read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return OrderEntry(
      id: fields[0] as String,
      dateKey: fields[1] as String,
      timestampMillis: (fields[2] as int?) ?? 0,
      kmOut: (fields[3] as num?)?.toDouble() ?? 0,
      kmBack: (fields[4] as num?)?.toDouble() ?? 0,
      notes: (fields[5] as String?) ?? '',
      status: (fields[6] as int?) ?? 0,
      pickupTimeMillis: fields[7] as int?,
      deliveredTimeMillis: fields[8] as int?,
      martArrivedTimeMillis: fields[9] as int?,
      gpsKmOut: (fields[10] as num?)?.toDouble() ?? 0,
      gpsKmBack: (fields[11] as num?)?.toDouble() ?? 0,
      outgoingDurationSec: (fields[12] as int?) ?? 0,
      returnDurationSec: (fields[13] as int?) ?? 0,
      routeOutLat: (fields[14] as List?)?.cast<double>() ?? const [],
      routeOutLng: (fields[15] as List?)?.cast<double>() ?? const [],
      routeBackLat: (fields[16] as List?)?.cast<double>() ?? const [],
      routeBackLng: (fields[17] as List?)?.cast<double>() ?? const [],
      roadOutLat: (fields[18] as List?)?.cast<double>() ?? const [],
      roadOutLng: (fields[19] as List?)?.cast<double>() ?? const [],
      roadBackLat: (fields[20] as List?)?.cast<double>() ?? const [],
      roadBackLng: (fields[21] as List?)?.cast<double>() ?? const [],
      phone: (fields[22] as String?) ?? '',
      countOnly: (fields[23] as bool?) ?? false,
      manualBonusEgp: (fields[24] as num?)?.toDouble() ?? 0,
      createdAtMillis: (fields[25] as int?) ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, OrderEntry obj) {
    writer
      ..writeByte(26)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.dateKey)
      ..writeByte(2)
      ..write(obj.timestampMillis)
      ..writeByte(3)
      ..write(obj.kmOut)
      ..writeByte(4)
      ..write(obj.kmBack)
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.status)
      ..writeByte(7)
      ..write(obj.pickupTimeMillis)
      ..writeByte(8)
      ..write(obj.deliveredTimeMillis)
      ..writeByte(9)
      ..write(obj.martArrivedTimeMillis)
      ..writeByte(10)
      ..write(obj.gpsKmOut)
      ..writeByte(11)
      ..write(obj.gpsKmBack)
      ..writeByte(12)
      ..write(obj.outgoingDurationSec)
      ..writeByte(13)
      ..write(obj.returnDurationSec)
      ..writeByte(14)
      ..write(obj.routeOutLat)
      ..writeByte(15)
      ..write(obj.routeOutLng)
      ..writeByte(16)
      ..write(obj.routeBackLat)
      ..writeByte(17)
      ..write(obj.routeBackLng)
      ..writeByte(18)
      ..write(obj.roadOutLat)
      ..writeByte(19)
      ..write(obj.roadOutLng)
      ..writeByte(20)
      ..write(obj.roadBackLat)
      ..writeByte(21)
      ..write(obj.roadBackLng)
      ..writeByte(22)
      ..write(obj.phone)
      ..writeByte(23)
      ..write(obj.countOnly)
      ..writeByte(24)
      ..write(obj.manualBonusEgp)
      ..writeByte(25)
      ..write(obj.createdAtMillis);
  }
}

// ---------------------------------------------------------------------------
// BreakInterval (typeId 4) + WorkSession (typeId 5)
// ---------------------------------------------------------------------------

@HiveType(typeId: 4)
class BreakInterval extends HiveObject {
  @HiveField(0)
  int startMillis;
  @HiveField(1)
  int? endMillis; // null => break still in progress

  BreakInterval({required this.startMillis, this.endMillis});

  int get durationMillis =>
      (endMillis ?? DateTime.now().millisecondsSinceEpoch) - startMillis;
}

class BreakIntervalAdapter extends TypeAdapter<BreakInterval> {
  @override
  final int typeId = 4;

  @override
  BreakInterval read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return BreakInterval(
      startMillis: fields[0] as int,
      endMillis: fields[1] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, BreakInterval obj) {
    writer
      ..writeByte(2)
      ..writeByte(0)
      ..write(obj.startMillis)
      ..writeByte(1)
      ..write(obj.endMillis);
  }
}

@HiveType(typeId: 5)
class WorkSession extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String dateKey; // calendar date the session belongs to
  @HiveField(2)
  int startMillis;
  @HiveField(3)
  int? endMillis; // null => session still active
  @HiveField(4)
  List<BreakInterval> breaks;
  @HiveField(5)
  String notes;
  @HiveField(6)
  int status; // 0=active, 1=onBreak, 2=finished
  // Manual-entry support:
  @HiveField(7)
  int? manualStartMinutes; // minutes since midnight
  @HiveField(8)
  int? manualEndMinutes;
  @HiveField(9)
  int manualBreakMinutes;
  @HiveField(10)
  bool isManual;

  WorkSession({
    required this.id,
    required this.dateKey,
    required this.startMillis,
    this.endMillis,
    List<BreakInterval>? breaks,
    this.notes = '',
    this.status = 0,
    this.manualStartMinutes,
    this.manualEndMinutes,
    this.manualBreakMinutes = 0,
    this.isManual = false,
  }) : breaks = breaks ?? [];

  bool get isActive => status == 0 || status == 1;
  bool get isOnBreak => status == 1;

  int get breakMillis => breaks.fold<int>(0, (s, b) => s + b.durationMillis);

  /// Net working milliseconds for timer sessions.
  int get netMillis {
    final end = endMillis ?? DateTime.now().millisecondsSinceEpoch;
    return (end - startMillis) - breakMillis;
  }

  /// Net working minutes (timer or manual).
  int get netMinutes {
    if (isManual) {
      final s = manualStartMinutes ?? 0;
      var e = manualEndMinutes ?? 0;
      if (e <= s) e += 24 * 60;
      final gross = e - s;
      return gross - manualBreakMinutes.clamp(0, gross);
    }
    return (netMillis / 60000).round().clamp(0, 1 << 30);
  }
}

class WorkSessionAdapter extends TypeAdapter<WorkSession> {
  @override
  final int typeId = 5;

  @override
  WorkSession read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (var i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return WorkSession(
      id: fields[0] as String,
      dateKey: fields[1] as String,
      startMillis: fields[2] as int,
      endMillis: fields[3] as int?,
      breaks: (fields[4] as List?)?.cast<BreakInterval>() ?? [],
      notes: (fields[5] as String?) ?? '',
      status: (fields[6] as int?) ?? 0,
      manualStartMinutes: fields[7] as int?,
      manualEndMinutes: fields[8] as int?,
      manualBreakMinutes: (fields[9] as int?) ?? 0,
      isManual: (fields[10] as bool?) ?? false,
    );
  }

  @override
  void write(BinaryWriter writer, WorkSession obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.dateKey)
      ..writeByte(2)
      ..write(obj.startMillis)
      ..writeByte(3)
      ..write(obj.endMillis)
      ..writeByte(4)
      ..write(obj.breaks)
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.status)
      ..writeByte(7)
      ..write(obj.manualStartMinutes)
      ..writeByte(8)
      ..write(obj.manualEndMinutes)
      ..writeByte(9)
      ..write(obj.manualBreakMinutes)
      ..writeByte(10)
      ..write(obj.isManual);
  }
}

// ---------------------------------------------------------------------------
// WeeklyReport (derived, not stored)
// ---------------------------------------------------------------------------

/// v26 auto work-hours rule (derived only — stored data is never rewritten):
/// when a day has NO recorded session minutes but at least one logged order
/// and a planned working schedule, the day's net planned minutes count as
/// worked. A recorded session always wins; a day off or a day with zero /
/// unrecorded orders earns no automatic credit.
int effectiveWorkMinutes({
  required int recordedMinutes,
  required int? orders,
  required DailySchedule? schedule,
}) {
  if (recordedMinutes > 0) return recordedMinutes;
  if (schedule == null || !schedule.isWorkingDay) return 0;
  if (orders == null || orders < 1) return 0;
  return schedule.netPlannedMinutes;
}

/// v27.40: whether an entry counts for pay/total. Normally this is
/// [OrderEntry.isCounted]; when the count-returned-as-normal setting
/// is ON, returned/cancelled orders count exactly like normal ones.
/// v27.41: this gate covers the order price and the flat/manual
/// bonuses only — the distance bonus is paid for every terminal
/// order (completed/returned/cancelled) regardless of the setting,
/// so it is resolved OUTSIDE this gate in buildWeeklyReport.
/// A cancelled-returning order (6) NEVER counts here, setting ON
/// or OFF: it joins the count only at the terminal cancelled
/// state 5 (and only then, when the setting is ON).
bool countsForPay(OrderEntry e, bool countReturnedAsNormal) =>
    e.isCounted || (countReturnedAsNormal && (e.isReturned || e.isCancelled));

/// v27 migration helper: a record's counted total under the
/// count-on-start rule. Before v27 every created entry incremented the
/// stored total immediately, so the total's non-entry part (bulk-count
/// base) is `storedTotal - entries.length`; under the new rule only
/// entries whose delivery started (status >= 1, never returned or
/// cancelled — see [OrderEntry.isCounted]) count.
int recomputedCountedOrders(DailyOrderRecord record) {
  final bulkBase = record.completedOrders - record.entries.length;
  final started = record.entries.where((e) => e.isCounted).length;
  return (bulkBase < 0 ? 0 : bulkBase) + started;
}

/// v27.1 migration helper: builds the count-only entries that replace a
/// record's legacy "undetailed" remainder — orders present in the
/// stored total but backed by no counted entry (before v27.1 a bulk log
/// stored ONLY the number, so such days showed 0/0 in the report's
/// entry-based day summary). The remainder is
/// `completedOrders - entries(counted)`, clamped at 0. The built
/// entries are born completed (status 3) at the record day's local
/// noon, so their place in the day's list is stable and the stored
/// total never changes — each new entry is already inside it.
List<OrderEntry> countOnlyEntriesForLegacyRemainder(DailyOrderRecord record) {
  final counted = record.entries.where((e) => e.isCounted).length;
  final remainder = record.completedOrders - counted;
  if (remainder <= 0) return const [];
  final parts = record.dateKey.split('-');
  final noon = DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
    12,
  );
  return [
    for (var i = 0; i < remainder; i++)
      OrderEntry(
        id: 'oe_mig_${record.dateKey}_$i',
        dateKey: record.dateKey,
        timestampMillis: noon.millisecondsSinceEpoch,
        status: 3,
        countOnly: true,
      ),
  ];
}

/// Derived tallies for the weekly report's day-summary card (v27.1).
/// [completed] and [total] additionally include the day's undetailed
/// remainder (counted orders with no counted entry — e.g. a legacy
/// bulk log not yet converted by the schema-11 migration), so a
/// bulk-only day never renders as 0/0. [returned] and [cancelled]
/// (v27.40) count the day's returned/cancelled entries; they are
/// never part of [completed]. [countReturnedAsNormal] mirrors the
/// setting of the same name: when true, returned/cancelled entries
/// also count toward the day's counted total (and pay).
/// v27.41: [totalAll] is the display "Total" — completed + returned
/// + cancelled (+ the undetailed remainder, already inside
/// [completed]); pending/in-progress are NOT in it, unlike [total]
/// which counts every entry. A cancelled-returning order (6) is
/// in-progress for this split: it enters [cancelled]/[totalAll]
/// only when its return trip finishes (status 5) — terminal-only,
/// like every other counter. Mirrors [WeeklyReport.totalOrdersAll]
/// for a single day (without any cloud override).
({
  int completed,
  int inProgress,
  int pending,
  int returned,
  int cancelled,
  int total,
  int totalAll
}) daySummaryTallies(DailyOrderRecord? record,
    {bool countReturnedAsNormal = false}) {
  final entries = record?.entries ?? const <OrderEntry>[];
  final counted =
      entries.where((e) => countsForPay(e, countReturnedAsNormal)).length;
  var undetailed = (record?.completedOrders ?? 0) - counted;
  if (undetailed < 0) undetailed = 0;
  final completed = entries.where((e) => e.status == 3).length + undetailed;
  final returned = entries.where((e) => e.status == 4).length;
  final cancelled = entries.where((e) => e.status == 5).length;
  return (
    completed: completed,
    inProgress: entries
        .where((e) => e.status == 1 || e.status == 2 || e.status == 6)
        .length,
    pending: entries.where((e) => e.status == 0).length,
    returned: returned,
    cancelled: cancelled,
    total: entries.length + undetailed,
    totalAll: completed + returned + cancelled,
  );
}

/// v27.41 item 7: which slice of a day's orders a list shows.
/// [all] is the history list (every entry, any status);
/// [completed] is the dashboard Complete card's list (status 3
/// only — returned/cancelled never appear, whatever the
/// countReturnedAsNormal setting says; that setting is pay-only);
/// [total] is the dashboard Total card's list (the terminal
/// orders — completed + returned + cancelled — matching the
/// display Total of [daySummaryTallies.totalAll] /
/// [WeeklyReport.totalOrdersAll], minus any undetailed remainder,
/// which has no entries to list). Pending/in-progress orders —
/// including a still-running cancelled return trip (6) — are in
/// neither [completed] nor [total].
enum DayOrdersFilter { all, completed, total }

/// The entries of a day visible under [filter], in input order.
/// Pure (no setting, no stored totals) so the Complete/Total
/// split can never drift with the pay setting.
List<OrderEntry> filterDayOrders(
    Iterable<OrderEntry> entries, DayOrdersFilter filter) {
  return switch (filter) {
    DayOrdersFilter.all => List<OrderEntry>.of(entries),
    DayOrdersFilter.completed => entries.where((e) => e.status == 3).toList(),
    DayOrdersFilter.total => entries.where((e) => e.isTerminal).toList(),
  };
}

/// Derived day status for report rows (v27) — computed live from the
/// day's data, never stored, so it flips automatically when orders are
/// added or deleted:
///
/// - At least one counted order -> a work day, whatever the schedule
///   says (even a scheduled day off that got worked).
/// - No counted orders, today or in the past -> a day off.
/// - No counted orders, in the future -> a day off only when the
///   schedule says so; a scheduled future work day gets no label yet.
enum DayStatus { workDay, dayOff, none }

DayStatus dayStatusFor({
  required int? orders,
  required bool isWorkingDay,
  required DateTime date,
  required DateTime today,
}) {
  if (orders != null && orders >= 1) return DayStatus.workDay;
  final d = DateTime(date.year, date.month, date.day);
  final t = DateTime(today.year, today.month, today.day);
  if (!d.isAfter(t)) return DayStatus.dayOff;
  return isWorkingDay ? DayStatus.none : DayStatus.dayOff;
}

/// Status chip for a day row on the weekly SCHEDULE screen (v27.3).
enum ScheduleDayChip { completed, inProgress, dayOff, notStarted }

/// Which chip the schedule screen shows for a day. Builds on
/// [dayStatusFor] (the report's single source of truth) with one
/// schedule-specific adjustment: today is not over yet, so a
/// scheduled WORKING day with no counted orders so far is still
/// "not started" — it only earns the day-off chip when the plan
/// itself marks the day off. A past day that ended with no counted
/// orders, and a plan-marked off day on any date, show day off.
ScheduleDayChip scheduleDayChipFor({
  required int countedOrders,
  required bool isWorkingDay,
  required bool workStartedToday,
  required DateTime date,
  required DateTime today,
}) {
  final status = dayStatusFor(
    orders: countedOrders,
    isWorkingDay: isWorkingDay,
    date: date,
    today: today,
  );
  if (status == DayStatus.workDay) return ScheduleDayChip.completed;
  final d = DateTime(date.year, date.month, date.day);
  final t = DateTime(today.year, today.month, today.day);
  final isToday = d == t;
  if (isToday && workStartedToday) return ScheduleDayChip.inProgress;
  if (status == DayStatus.dayOff && !(isToday && isWorkingDay)) {
    return ScheduleDayChip.dayOff;
  }
  return ScheduleDayChip.notStarted;
}

/// DistanceBonusTier + distanceBonusFor moved to bonus_periods.dart
/// in v27.16 (re-exported from this file, so existing imports keep
/// working) — the period model owns the tier type now.

class DayBreakdown {
  final String dateKey;
  final int? orders; // null => unrecorded; the PAY count (see
  // WeeklyReport.totalOrders) — returned/cancelled are in it only
  // when countReturnedAsNormal is ON.

  /// v27.41: display "Total" for the day — completed + returned +
  /// cancelled entries plus the undetailed remainder (counted
  /// orders with no counted entry, mirroring the legacy fallback
  /// in buildWeeklyReport). Pending/in-progress orders are NOT in
  /// it. Display only: pay, averages and goals keep using
  /// [orders]. 0 for an unrecorded day.
  final int ordersAll;
  final int workMinutes; // effective minutes (recorded, else v26 auto-hours)
  final double plannedHours;
  final bool isWorkingDay;
  final double kmOut; // detailed entries only
  final double kmBack; // detailed entries only

  /// v27.5: Σ distance bonuses of the day's terminal orders
  /// (completed/returned/cancelled since v27.41; 0 when the
  /// feature is off for the day's week).
  final double distanceBonus;

  /// v27.5: Σ manual per-order bonuses of the day's counted orders —
  /// independent of the distance-bonus toggles.
  final double manualBonus;

  /// v27.6: Σ flat per-order bonuses of the day — counted orders ×
  /// the settings' flat amount (0 when the flat bonus is off).
  final double flatBonus;

  /// v27.40: Σ time-based per-order prices of the day's counted
  /// orders (0 in fixed-price mode — the fixed price is applied by
  /// [WeeklyReport.salaryTotal] instead). v27.41: resolved per
  /// order against its PICKUP instant (creation fallback) — unlike
  /// the flat bonus, which stays on the creation instant.
  final double orderEarnings;

  const DayBreakdown({
    required this.dateKey,
    required this.orders,
    this.ordersAll = 0,
    required this.workMinutes,
    required this.plannedHours,
    required this.isWorkingDay,
    this.kmOut = 0,
    this.kmBack = 0,
    this.distanceBonus = 0,
    this.manualBonus = 0,
    this.flatBonus = 0,
    this.orderEarnings = 0,
  });

  double get kmTotal => kmOut + kmBack;
}

class WeeklyReport {
  final String weekStartKey;
  final String weekEndKey;

  /// The PAY order count: Σ [DayBreakdown.orders]. Drives salary,
  /// paid days, averages and the dashboard goal — v27.41 does NOT
  /// change its meaning. For the display "Total" (returned and
  /// cancelled included) use [totalOrdersAll].
  final int totalOrders;
  final double totalRecordedHours;
  final double totalPlannedHours;
  final List<DayBreakdown> days;
  final double? averageOrdersPerWorkingDay;
  final double? averageHoursPerWorkingDay;
  final double? ordersPerWorkingHour;
  final String? bestDayKey;
  final List<String> missingRecordDates;
  final int recordedDaysCount;

  /// v27: days that earn the salary's daily fixed pay — days with at
  /// least one counted order (completedOrders >= 1). A record holding
  /// 0 orders, or a session-only day, does NOT earn the daily fixed pay.
  final int paidDaysCount;
  final double totalKmOut;
  final double totalKmBack;

  /// v27.5: Σ distance bonuses across the week (already resolved
  /// against the week's effective on/off flag — 0 when off).
  final double totalDistanceBonus;

  /// v27.5: Σ manual per-order bonuses across the week.
  final double totalManualBonus;

  /// v27.5: the week's EFFECTIVE distance-bonus flag (per-week
  /// override ?? global default), resolved when the report was built,
  /// so displays never disagree with the totals.
  final bool distanceBonusEnabled;

  /// v27.16: the flat bonus active on the week's LAST day (EGP),
  /// display-only. Totals NEVER use this: [totalFlatBonus] sums the
  /// per-day amounts, because different days in one week can carry
  /// different amounts (set/change/delete mid-week).
  final double flatOrderBonusEgp;

  const WeeklyReport({
    required this.weekStartKey,
    required this.weekEndKey,
    required this.totalOrders,
    required this.totalRecordedHours,
    required this.totalPlannedHours,
    required this.days,
    required this.averageOrdersPerWorkingDay,
    required this.averageHoursPerWorkingDay,
    required this.ordersPerWorkingHour,
    required this.bestDayKey,
    required this.missingRecordDates,
    required this.recordedDaysCount,
    this.paidDaysCount = 0,
    this.totalKmOut = 0,
    this.totalKmBack = 0,
    this.totalDistanceBonus = 0,
    this.totalManualBonus = 0,
    this.distanceBonusEnabled = true,
    this.flatOrderBonusEgp = 0,
  });

  double get totalKm => totalKmOut + totalKmBack;

  /// v27.41: display "Total" for the week — Σ [DayBreakdown.ordersAll]
  /// (completed + returned + cancelled + undetailed remainder).
  /// Display only; never feeds pay (that is [totalOrders]).
  int get totalOrdersAll => days.fold(0, (sum, d) => sum + d.ordersAll);

  /// v27.40: Σ per-day time-based order earnings — the week's
  /// order-price total when per-order pricing is on (0 in
  /// fixed-price mode, where [salaryTotal] applies the fixed price
  /// instead).
  double get totalOrderEarnings =>
      days.fold(0.0, (sum, d) => sum + d.orderEarnings);

  /// v27.17: Σ flat per-order bonuses — the sum of each day's
  /// [DayBreakdown.flatBonus], each itself the sum of that day's
  /// counted orders resolved against the flat amount active at
  /// EACH ORDER'S OWN creation instant. Multiplying totalOrders
  /// by any single current amount would reintroduce the old bug
  /// (past orders paid at today's rate, deleted bonuses erased,
  /// same-day splits lost).
  double get totalFlatBonus => days.fold(0.0, (sum, d) => sum + d.flatBonus);

  /// THE salary formula (v27.5, extended v27.6) — the single
  /// computation every earnings surface uses (weekly report card,
  /// Home card, PDF export): counted orders × order price + paid
  /// days × daily fixed pay + distance bonuses + manual bonuses +
  /// flat per-order bonuses.
  ///
  /// v27.40: with [perOrderPricing] true, the order-price part is
  /// [totalOrderEarnings] (each counted order priced by its pickup
  /// time of day, v27.41) and there is NO daily fixed pay. Bonuses
  /// (flat + distance + manual) apply on top in BOTH modes,
  /// exactly as before — and since v27.41 the distance part also
  /// covers returned/cancelled orders even when they do not count
  /// for pay.
  double salaryTotal({
    required double orderPrice,
    required double dailyFixedPay,
    bool perOrderPricing = false,
  }) =>
      (perOrderPricing ? totalOrderEarnings : totalOrders * orderPrice) +
      (perOrderPricing ? 0 : paidDaysCount * dailyFixedPay) +
      totalDistanceBonus +
      totalManualBonus +
      totalFlatBonus;
}
