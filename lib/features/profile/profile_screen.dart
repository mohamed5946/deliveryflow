import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show Importance;
import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/models.dart';
import '../../core/app_lock/app_lock_service.dart';
import '../../core/cloud/cloud_providers.dart';
import '../../core/developer/developer_mode.dart';
import '../../core/logging/app_log_service.dart';
import '../../core/money_format.dart';
import '../../core/notifications/battery_optimization.dart';
import '../../core/providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_system.dart';
import '../../theme/staggered_entrance.dart';
import '../../theme/theme_reveal.dart';
import '../../theme/top_snack_bar.dart';
import '../../theme/pressable.dart';
import '../../theme/tactile_buttons.dart';
import '../registration/elite_trial_invite_button.dart';
import '../registration/glass_otp.dart';
import '../reminders/religious_reminders.dart';

/// Profile / account hub: the single settings control center.
/// Replaces the standalone settings page — the bottom-nav "حسابي" tab
/// and the dashboard avatar both land here.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _setupNameCtrl;
  final _nameFocus = FocusNode();
  Timer? _nameDebounce;
  final _picker = ImagePicker();
  bool _pickingPhoto = false;

  /// v21: real staged photo-save progress — picked → copied → saved.
  /// Advances only on real stages, never by timer.
  double _photoProgress = 0;

  /// v23: real app version from the installed package (never hardcoded).
  /// Null while loading — the version row shows an empty value until then
  /// (no fake placeholder).
  String? _appVersion;

  /// v27.24: OS app-lock capability. Null while checking (toggle stays
  /// enabled and the enable path re-checks); false disables the toggle
  /// with an explanation instead of a fake ON state.
  bool? _appLockAvailable;

  @override
  void initState() {
    super.initState();
    final name = ref.read(settingsProvider).displayName;
    _nameCtrl = TextEditingController(text: name);
    _setupNameCtrl = TextEditingController();
    _nameFocus.addListener(() {
      // When the field loses focus, flush any pending debounced save.
      if (!_nameFocus.hasFocus) _flushNameSave();
    });
    _loadAppVersion();
    _loadAppLockAvailability();
  }

  /// v27.24: probe OS auth capability once for the toggle's enabled state.
  /// v27.26: probe failures are logged (they used to vanish silently).
  Future<void> _loadAppLockAvailability() async {
    try {
      final ok = await ref.read(appLockServiceProvider).canUseLock();
      if (!mounted) return;
      if (!ok) {
        ref.read(appLogServiceProvider).warn(
              AppLogCategory.settings,
              'App lock capability probe: OS reports no auth capability',
            );
      }
      setState(() => _appLockAvailable = ok);
    } catch (e) {
      if (!mounted) return;
      ref.read(appLogServiceProvider).error(
            AppLogCategory.settings,
            'App lock capability probe failed',
            error: e,
          );
      setState(() => _appLockAvailable = false);
    }
  }

  /// v27.26: maps a structured auth failure to the specific user
  /// message. The generic toast survives only for unknown failures.
  String _appLockFailureMessage(
      AppLocalizations l10n, AppLockAuthResult result) {
    return switch (result.failure) {
      AppLockFailure.notEnrolled => l10n.appLockNoBiometrics,
      AppLockFailure.notAvailable => l10n.appLockHardwareUnavailable,
      AppLockFailure.lockedOut => l10n.appLockLockedOut,
      AppLockFailure.busy => l10n.appLockBusy,
      AppLockFailure.cancelled => l10n.appLockAuthCancelled,
      _ => l10n.appLockAuthFailed,
    };
  }

  /// v23: reads the real version (e.g. 23.0.0+25) from the installed APK.
  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _appVersion = '${info.version}+${info.buildNumber}');
    } catch (_) {
      // Leave null — the row shows empty rather than a fake version.
    }
  }

  /// v23: version row value — real version once loaded, empty before that.
  String _versionValue(AppLocalizations l10n) =>
      _appVersion == null ? '' : '${l10n.versionLabel}: $_appVersion';

  @override
  void dispose() {
    _nameDebounce?.cancel();
    _nameCtrl.dispose();
    _setupNameCtrl.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _onNameChanged(String _) {
    _nameDebounce?.cancel();
    _nameDebounce = Timer(const Duration(milliseconds: 700), _flushNameSave);
  }

  Future<void> _flushNameSave() async {
    _nameDebounce?.cancel();
    final trimmed = _nameCtrl.text.trim();
    final current = ref.read(settingsProvider).displayName;
    if (trimmed == current) return;
    await ref
        .read(settingsProvider.notifier)
        .update((s) => s..displayName = trimmed);
  }

  /// Pick a photo from the gallery, copy it into the app documents dir as
  /// `profile_photo.jpg` (deleting the previous one), and persist the path.
  Future<void> _pickPhoto() async {
    if (_pickingPhoto) return;
    setState(() {
      _pickingPhoto = true;
      _photoProgress = 0;
    });
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        imageQuality: 85,
      );
      if (x == null) return;
      // v21 stage 1/3: image picked from the gallery.
      if (mounted) setState(() => _photoProgress = 1 / 3);
      final dir = await getApplicationDocumentsDirectory();
      final dest = File('${dir.path}/profile_photo.jpg');
      final settings = ref.read(settingsProvider);
      // Delete the previous saved photo if it lived somewhere else.
      if (settings.photoPath.isNotEmpty && settings.photoPath != dest.path) {
        try {
          await File(settings.photoPath).delete();
        } catch (_) {}
      }
      await File(x.path).copy(dest.path);
      // v21 stage 2/3: file copied into app storage.
      if (mounted) setState(() => _photoProgress = 2 / 3);
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s..photoPath = dest.path);
      // v21 stage 3/3: settings persisted — exactly 1.0 when done.
      if (mounted) setState(() => _photoProgress = 1);
      if (mounted) {
        showTopSnackBar(context, AppLocalizations.of(context).done);
      }
    } catch (_) {
      // Gallery cancelled / unavailable — stay silent, nothing to persist.
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _pickTime({
    required TimeOfDay initial,
    required Future<void> Function(TimeOfDay) onPick,
  }) async {
    final t = await showTimePicker(context: context, initialTime: initial);
    if (t != null) await onPick(t);
  }

  Future<void> _askNumber({
    required String title,
    required String initial,
    required Future<void> Function(double?) onDone,
    bool decimal = false,
  }) async {
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => GlassAlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: decimal
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.number,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(l10n.ok)),
        ],
      ),
    );
    if (v == null) return;
    await onDone(v.isEmpty ? null : double.tryParse(v));
  }

  /// Compact number for settings values: 12 not 12.0, 12.5 stays 12.5.
  String _fmtNum(double v) =>
      v.truncateToDouble() == v ? v.toInt().toString() : v.toString();

  /// v27.5: edits one distance-bonus tier as a (from-km, bonus-EGP)
  /// pair through the standard number dialogs, one after the other.
  /// Cancelling either dialog — or clearing a value — aborts the edit
  /// and leaves the tier untouched.
  Future<void> _editDistanceBonusTier(int index) async {
    final l10n = AppLocalizations.of(context);
    final settings = ref.read(settingsProvider);
    final fromKms = [
      settings.distanceBonusTier1Km,
      settings.distanceBonusTier2Km,
      settings.distanceBonusTier3Km,
    ];
    final amounts = [
      settings.distanceBonusTier1Egp,
      settings.distanceBonusTier2Egp,
      settings.distanceBonusTier3Egp,
    ];
    double? fromKm;
    var answered = false;
    await _askNumber(
      title: l10n.distanceBonusFromKmTitle,
      initial: _fmtNum(fromKms[index]),
      decimal: true,
      onDone: (v) async {
        answered = true;
        fromKm = v;
      },
    );
    if (!answered || fromKm == null) return;
    double? amount;
    answered = false;
    await _askNumber(
      title: l10n.distanceBonusAmountTitle,
      initial: _fmtNum(amounts[index]),
      decimal: true,
      onDone: (v) async {
        answered = true;
        amount = v;
      },
    );
    if (!answered || amount == null) return;
    final km = fromKm!;
    final egp = amount!;
    // v27.17: editing a tier starts a new distance period from
    // THIS INSTANT with the new tiers when a period is open
    // (orders created before now keep the old tiers — even orders
    // from earlier today); when the bonus is off, the edit only
    // updates the presets and creates no period.
    final tierAt = DateTime.now().millisecondsSinceEpoch;
    await ref.read(settingsProvider.notifier).update((s) {
      final tiers = List<DistanceBonusTier>.from(s.distanceBonusTiers);
      tiers[index] = DistanceBonusTier(fromKm: km, bonusEgp: egp);
      s.applyDistanceTiers(tiers, tierAt);
      return s;
    });
    ref.read(appLogServiceProvider).info(
          AppLogCategory.settings,
          'Distance bonus tier ${index + 1} updated: from ${km}km -> '
          '$egp EGP (effective at $tierAt; orders created before '
          'now keep old tiers)',
        );
  }

  /// v27.40: one per-order price period row — "08:00 – 20:00 •
  /// 61 EGP", tap to edit start/end/price in one dialog, delete
  /// icon on the side (disabled while it is the only period left,
  /// so pricing can never end up with zero periods).
  Widget _pricePeriodRow(BuildContext ctx, WidgetRef ref,
      List<OrderPricePeriod> periods, int index) {
    final l10n = AppLocalizations.of(ctx);
    final p = periods[index];
    final start =
        TimeOfDay(hour: p.startMinutes ~/ 60, minute: p.startMinutes % 60);
    final end = TimeOfDay(hour: p.endMinutes ~/ 60, minute: p.endMinutes % 60);
    final text = Theme.of(ctx).textTheme;
    final scheme = Theme.of(ctx).colorScheme;
    return _innerCard(
      child: Row(
        children: [
          Expanded(
            child: Pressable(
              onTap: () => _editOrderPricePeriod(index),
              borderRadius: BorderRadius.circular(24),
              child: Row(
                children: [
                  const Icon(Icons.schedule_rounded,
                      color: LiquidPalette.primaryBlue, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${start.format(ctx)} – ${end.format(ctx)} • '
                      '${formatMoney(p.priceEgp)} ${l10n.egpUnit}',
                      softWrap: true,
                      style: text.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            color: scheme.error,
            tooltip: l10n.delete,
            onPressed: periods.length <= 1
                ? null
                : () async {
                    final next = List<OrderPricePeriod>.from(periods)
                      ..removeAt(index);
                    await ref
                        .read(settingsProvider.notifier)
                        .update((s) => s..orderPricePeriods = next);
                    ref.read(appLogServiceProvider).info(
                          AppLogCategory.settings,
                          'Order price period deleted: '
                          '${p.startMinutes}-${p.endMinutes} '
                          '-> ${p.priceEgp} EGP '
                          '(${next.length} period(s) left)',
                        );
                  },
          ),
        ],
      ),
    );
  }

  /// v27.40: edits one per-order price period ([index] null = add a
  /// new one) — start time, end time and price in ONE dialog.
  /// Validation on save: price >= 0, start != end, and no overlap
  /// with the other periods. A failed validation shows the reason
  /// inside the dialog and saves nothing.
  Future<void> _editOrderPricePeriod(int? index) async {
    final l10n = AppLocalizations.of(context);
    final settings = ref.read(settingsProvider);
    final periods = settings.orderPricePeriods;
    final existing = index != null ? periods[index] : null;
    var start = TimeOfDay(
        hour: (existing?.startMinutes ?? 0) ~/ 60,
        minute: (existing?.startMinutes ?? 0) % 60);
    var end = TimeOfDay(
        hour: (existing?.endMinutes ?? 60) ~/ 60,
        minute: (existing?.endMinutes ?? 60) % 60);
    final priceCtrl = TextEditingController(
        text: existing == null ? '' : _fmtNum(existing.priceEgp));
    var error = '';
    final candidate = await showDialog<OrderPricePeriod>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> pickTime(bool isStart) async {
            final t = await showTimePicker(
              context: ctx,
              initialTime: isStart ? start : end,
            );
            if (t != null) {
              setDialogState(() {
                if (isStart) {
                  start = t;
                } else {
                  end = t;
                }
              });
            }
          }

          return GlassAlertDialog(
            title: Text(
                index == null ? l10n.addPricePeriod : l10n.editPricePeriod),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _timeRow2(
                        label: l10n.pricePeriodStart,
                        time: start,
                        onTap: () => pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _timeRow2(
                        label: l10n.pricePeriodEnd,
                        time: end,
                        onTap: () => pickTime(false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: l10n.pricePeriodPrice,
                    suffixText: l10n.egpUnit,
                  ),
                ),
                if (error.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () {
                  final price = double.tryParse(priceCtrl.text.trim());
                  final next = OrderPricePeriod(
                    startMinutes: start.hour * 60 + start.minute,
                    endMinutes: end.hour * 60 + end.minute,
                    priceEgp: price ?? -1,
                  );
                  String? problem;
                  if (price == null || price < 0) {
                    problem = l10n.pricePeriodInvalidPrice;
                  } else if (next.startMinutes == next.endMinutes) {
                    problem = l10n.pricePeriodInvalid;
                  } else if (orderPricePeriodOverlapsOthers(
                    periods,
                    next,
                    ignoreIndex: index ?? -1,
                  )) {
                    problem = l10n.pricePeriodOverlap;
                  }
                  if (problem != null) {
                    setDialogState(() => error = problem!);
                    return;
                  }
                  Navigator.of(ctx).pop(next);
                },
                child: Text(l10n.save),
              ),
            ],
          );
        },
      ),
    );
    priceCtrl.dispose();
    if (candidate == null) return;
    final next = List<OrderPricePeriod>.from(periods);
    if (index == null) {
      next.add(candidate);
    } else {
      next[index] = candidate;
    }
    await ref
        .read(settingsProvider.notifier)
        .update((s) => s..orderPricePeriods = next);
    ref.read(appLogServiceProvider).info(
          AppLogCategory.settings,
          'Order price period ${index == null ? 'added' : 'updated'}: '
          '${candidate.startMinutes}-${candidate.endMinutes} -> '
          '${candidate.priceEgp} EGP',
        );
  }

  Future<void> _backup() async {
    final l10n = AppLocalizations.of(context);
    try {
      final db = ref.read(databaseServiceProvider);
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          '${dir.path}/deliveryflow_backup_${DateTime.now().millisecondsSinceEpoch}.json');
      await file.writeAsString(db.backupJson());
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: 'DeliveryFlow backup',
      ));
      if (mounted) {
        showTopSnackBar(context, l10n.backupCreated);
      }
    } catch (_) {
      if (mounted) {
        showTopSnackBar(context, l10n.backupFailed);
      }
    }
  }

  Future<void> _restore() async {
    final l10n = AppLocalizations.of(context);
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null || picked.path == null) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlertDialog(
        title: Text(l10n.restoreBackup),
        content: Text(l10n.clearAllConfirmBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.confirm)),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final content = await File(picked.path!).readAsString();
      await ref.read(databaseServiceProvider).restoreFromJson(content);
      bumpDataVersion(ref);
      if (mounted) {
        showTopSnackBar(context, l10n.backupRestored);
      }
    } catch (_) {
      if (mounted) {
        showTopSnackBar(context, l10n.backupFailed);
      }
    }
  }

  Future<void> _clearAll() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => GlassAlertDialog(
        title: Text(l10n.clearAllConfirmTitle),
        content: Text(l10n.clearAllConfirmBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel)),
          // Tactile hold-to-delete: a tap cannot erase everything;
          // only a completed hold pops true and clears the data.
          TactileHoldDeleteButton(
            label: l10n.delete,
            holdLabel: l10n.holdToDelete,
            onConfirmed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(databaseServiceProvider).clearAll();
    await ref.read(notificationServiceProvider).cancelAll();
    bumpDataVersion(ref);
    if (mounted) {
      showTopSnackBar(context, l10n.done);
    }
  }

  Future<void> _exportCsv() async {
    final l10n = AppLocalizations.of(context);
    final db = ref.read(databaseServiceProvider);
    await SharePlus.instance.share(ShareParams(
      text: db.exportCsv(),
      subject: 'deliveryflow.csv',
    ));
    if (mounted) {
      showTopSnackBar(context, l10n.csvExported);
    }
  }

  /// Enable a reminder toggle: request permission, then turn the reminder
  /// on together with the master notifications switch (reminders only fire
  /// when the master switch is on).
  Future<void> _setReminder(
    bool v, {
    required bool daily,
  }) async {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    if (v) {
      try {
        final ok =
            await ref.read(notificationServiceProvider).requestPermission();
        if (!ok && mounted) {
          showTopSnackBar(context, l10n.notificationPermissionNeeded);
        }
      } catch (_) {}
      await notifier.update((s) {
        if (daily) {
          s.dailyReminderEnabled = true;
        } else {
          s.scheduleReminderEnabled = true;
        }
        s.notificationsEnabled = true;
        return s;
      });
    } else {
      await notifier.update((s) {
        if (daily) {
          s.dailyReminderEnabled = false;
        } else {
          s.scheduleReminderEnabled = false;
        }
        return s;
      });
    }
  }

  /// v26: shift-end reminder toggle — the time comes from the work
  /// schedule, so there is no time picker for this one.
  Future<void> _setShiftEndReminder(bool v) async {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    if (v) {
      try {
        final ok =
            await ref.read(notificationServiceProvider).requestPermission();
        if (!ok && mounted) {
          showTopSnackBar(context, l10n.notificationPermissionNeeded);
        }
      } catch (_) {}
      await notifier.update((s) {
        s.shiftEndReminderEnabled = true;
        s.notificationsEnabled = true;
        return s;
      });
    } else {
      await notifier.update((s) => s..shiftEndReminderEnabled = false);
    }
  }

  // ── Bottom sheets ──────────────────────────────────────────

  /// v27.25: animated circular-reveal theme switch. The tapped row's
  /// centre is the reveal origin; the choice is persisted only when the
  /// reveal animation finishes (see theme_reveal.dart). DeliveryFlow has
  /// a single theme control (these Settings rows); there is no separate
  /// home-screen theme toggle to wrap.
  Future<void> _onThemeModeTap(int mode, BuildContext rowCtx) async {
    final settings = ref.read(settingsProvider);
    if (settings.themeMode == mode) return;
    final controller = ref.read(themeRevealControllerProvider);
    if (controller.busy) return;
    final targetBrightness = switch (mode) {
      1 => Brightness.light,
      2 => Brightness.dark,
      // System: resolve the OS brightness right now; mid-session OS
      // flips are still followed natively by themeMode: system.
      _ => MediaQuery.platformBrightnessOf(rowCtx),
    };
    final targetTheme = targetBrightness == Brightness.dark
        ? AppTheme.dark(settings.themePreset)
        : AppTheme.light(settings.themePreset);
    final box = rowCtx.findRenderObject() as RenderBox?;
    final origin = box == null
        ? MediaQuery.sizeOf(rowCtx).center(Offset.zero)
        : box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2));
    final pixelRatio = MediaQuery.devicePixelRatioOf(rowCtx);
    await performThemeReveal(
      controller: controller,
      origin: origin,
      isToDark: targetBrightness == Brightness.dark,
      targetTheme: targetTheme,
      animationsDisabled: MediaQuery.disableAnimationsOf(rowCtx),
      capture: () => captureThemeRevealImage(pixelRatio),
      setOverride: (theme) =>
          ref.read(themeOverrideProvider.notifier).state = theme,
      clearOverride: () =>
          ref.read(themeOverrideProvider.notifier).state = null,
      persist: () async {
        await ref
            .read(settingsProvider.notifier)
            .update((s) => s..themeMode = mode);
      },
    );
  }

  // ── Build: settings main page (elite-settings trial) ─────────
  //
  // Mohamed's confirmed layout, exactly:
  //   * The profile card is FIXED at the top; only the settings
  //     groups scroll underneath it.
  //   * The main page shows ONLY the main setting buttons. Related
  //     buttons are grouped inside one large outer card per domain,
  //     with the group name above the buttons inside that card.
  //   * NO inner controls on the main page: no toggles, radios,
  //     values or info rows. Every inner setting lives inside its
  //     own button's page (weekly goals inside Application, salary
  //     internals inside Salary, and so on).
  //   * Every main button/function that existed before is present
  //     exactly once, in the original raised inner-card shape:
  //       الحساب والشغل        trial invite, cloud account,
  //                            management (managers), Application,
  //                            Salary
  //       التوصيل والموقع      automatic navigation, mart location
  //       الإشعارات والتذكيرات notifications (+ religious reminders
  //                            and reminder health inside its page)
  //       المظهر واللغة        appearance, language, time format
  //       الأمان والخصوصية     app lock, privacy
  //       البيانات والمزامنة   data management, updates
  //       الدعم والتشخيص       about, developer mode (diagnostics
  //                            inside its page once unlocked)

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    // v27.33: Management is visible ONLY to signed-in managers, and
    // never while mustChangePassword is set (forced-change gate).
    final cloudAccount = ref.watch(cloudAccountProvider).account;
    final showManagement = cloudAccount != null &&
        cloudAccount.isManager &&
        !cloudAccount.mustChangePassword;

    // Keep the header name field in sync with the stored name when it
    // changes elsewhere (e.g. the first-run setup fields below).
    if (!_nameFocus.hasFocus && _nameCtrl.text != settings.displayName) {
      _nameCtrl.text = settings.displayName;
    }

    return GlassScaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            // Mohamed's confirmed layout: the profile card stays
            // fixed at the top; only the seven settings groups
            // scroll underneath it.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: settings.displayName.isEmpty
                  ? _setupCard(l10n, settings)
                  : _identityCard(l10n, settings),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('settingsGroupsScroll'),
                padding: EdgeInsets.fromLTRB(
                    16, 4, 16, 16 + GlassTokens.navClearanceOf(context)),
                // First-entry stagger only: StaggeredScope marks each
                // card seen once; scrolling back or switching tabs
                // never re-hides a card that was already shown.
                child: StaggeredScope(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _groupCard(
                        index: 0,
                        id: 'accountWork',
                        title: l10n.settingsGroupAccountWork,
                        children:
                            _accountWorkButtons(l10n, showManagement),
                      ),
                      _groupCard(
                        index: 1,
                        id: 'deliveryLocation',
                        title: l10n.settingsGroupDeliveryLocation,
                        children: _deliveryButtons(l10n),
                      ),
                      _groupCard(
                        index: 2,
                        id: 'notificationsReminders',
                        title: l10n.settingsGroupNotificationsReminders,
                        children: _notificationButtons(l10n),
                      ),
                      _groupCard(
                        index: 3,
                        id: 'appearanceLanguage',
                        title: l10n.settingsGroupAppearanceLanguage,
                        children: _appearanceButtons(l10n),
                      ),
                      _groupCard(
                        index: 4,
                        id: 'securityPrivacy',
                        title: l10n.settingsGroupSecurityPrivacy,
                        children: _securityButtons(l10n),
                      ),
                      _groupCard(
                        index: 5,
                        id: 'dataSync',
                        title: l10n.settingsGroupDataSync,
                        children: _dataButtons(l10n),
                      ),
                      _groupCard(
                        index: 6,
                        id: 'supportDiagnostics',
                        title: l10n.settingsGroupSupportDiagnostics,
                        children: _supportButtons(l10n),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One large outer settings card. The group name sits above the
  /// related main buttons inside it; every button keeps the
  /// original raised inner-card shape. No decorative group icon or
  /// description, and no inner controls: title + main buttons only.
  Widget _groupCard({
    required int index,
    required String id,
    required String title,
    required List<Widget> children,
  }) {
    final text = Theme.of(context).textTheme;
    return StaggeredItem(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SettingsGroupCard(
          key: ValueKey('settingsGroup-$id'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  title,
                  softWrap: true,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _innerCard({
    Key? key,
    required Widget child,
    VoidCallback? onTap,
    bool selected = false,
    bool destructive = false,
  }) =>
      SettingsInnerCard(
        key: key,
        onTap: onTap,
        selected: selected,
        destructive: destructive,
        child: child,
      );

  /// Small sub-heading inside a group card (e.g. المرتب inside
  /// الحساب والشغل). Never repeats the group title.
  Widget _subhead(String title) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
      child: Text(title,
          softWrap: true,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    );
  }

  /// One main setting button on the main page: the original raised
  /// inner-card shape (icon + full label + chevron), nothing else.
  Widget _mainButton({
    required String id,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      _menuRow(
        key: ValueKey('settingsMain-$id'),
        icon: icon,
        label: label,
        onTap: onTap,
      );

  /// A main button that opens its own page holding exactly that
  /// button's inner settings. The title is resolved from l10n inside
  /// the page, so switching Arabic/English updates it live.
  Widget _detailButton({
    required String id,
    required IconData icon,
    required String Function(AppLocalizations) title,
    required List<Widget> Function(BuildContext, WidgetRef) bodyBuilder,
  }) {
    final l10n = AppLocalizations.of(context);
    return _mainButton(
      id: id,
      icon: icon,
      label: title(l10n),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsDetailPage(
            title: title,
            bodyBuilder: bodyBuilder,
          ),
        ),
      ),
    );
  }

  List<Widget> _accountWorkButtons(
      AppLocalizations l10n, bool showManagement) {
    return [
      // Identity/setup is the fixed profile card above the scroll
      // area, so it is intentionally not duplicated in this group.
      // Elite-trial builds only (compile-time flag): invite-code
      // page preview. Renders nothing in production.
      const EliteTrialInviteButton(),
      _mainButton(
        id: 'cloudAccount',
        icon: Icons.cloud_rounded,
        label: l10n.cloudAccountLabel,
        onTap: () => context.push('/cloud-account'),
      ),
      if (showManagement)
        _mainButton(
          id: 'management',
          icon: Icons.supervisor_account_rounded,
          label: l10n.managementLabel,
          onTap: () => context.push('/management'),
        ),
      // Application: weekly goals + default break live inside here.
      _detailButton(
        id: 'application',
        icon: Icons.apps_rounded,
        title: (l) => l.appSection,
        bodyBuilder: (ctx, ref) => [
          _subhead(AppLocalizations.of(ctx).workPrefsSection),
          ..._workPrefsRows(ctx, ref),
        ],
      ),
      // Salary: every salary internal lives inside here.
      _detailButton(
        id: 'salary',
        icon: Icons.payments_rounded,
        title: (l) => l.salarySection,
        bodyBuilder: _salaryRows,
      ),
    ];
  }

  List<Widget> _deliveryButtons(AppLocalizations l10n) {
    return [
      _mainButton(
        id: 'autoNav',
        icon: Icons.navigation_rounded,
        label: l10n.autoNavSection,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AutomaticNavigationSettingsPage(),
          ),
        ),
      ),
      _mainButton(
        id: 'martLocation',
        icon: Icons.store_rounded,
        label: l10n.martLocationLabel,
        onTap: () => context.push('/mart-picker'),
      ),
    ];
  }

  List<Widget> _notificationButtons(AppLocalizations l10n) {
    return [
      _detailButton(
        id: 'notifications',
        icon: Icons.notifications_rounded,
        title: (l) => l.notificationsSection,
        bodyBuilder: (ctx, ref) {
          final settings = ref.watch(settingsProvider);
          return _notificationRows(
            l10n: AppLocalizations.of(ctx),
            settings: settings,
            notifier: ref.read(settingsProvider.notifier),
            dailyTime: TimeOfDay(
                hour: settings.dailyReminderHour,
                minute: settings.dailyReminderMinute),
          );
        },
      ),
    ];
  }

  List<Widget> _appearanceButtons(AppLocalizations l10n) {
    return [
      _detailButton(
        id: 'appearance',
        icon: Icons.palette_rounded,
        title: (l) => l.appearanceSection,
        bodyBuilder: _appearanceRows,
      ),
      _detailButton(
        id: 'language',
        icon: Icons.language_rounded,
        title: (l) => l.languageSection,
        bodyBuilder: _languageRows,
      ),
      _detailButton(
        id: 'timeFormat',
        icon: Icons.schedule_rounded,
        title: (l) => l.timeFormatSection,
        bodyBuilder: _timeFormatRows,
      ),
    ];
  }

  List<Widget> _appearanceRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return [
      Builder(
        builder: (rowCtx) => _radioRow(
          icon: Icons.brightness_auto_rounded,
          label: l10n.themeSystem,
          selected: settings.themeMode == 0,
          onTap: () => _onThemeModeTap(0, rowCtx),
        ),
      ),
      const SizedBox(height: 4),
      Builder(
        builder: (rowCtx) => _radioRow(
          icon: Icons.wb_sunny_rounded,
          label: l10n.themeLight,
          selected: settings.themeMode == 1,
          onTap: () => _onThemeModeTap(1, rowCtx),
        ),
      ),
      const SizedBox(height: 4),
      Builder(
        builder: (rowCtx) => _radioRow(
          icon: Icons.nightlight_rounded,
          label: l10n.themeDark,
          selected: settings.themeMode == 2,
          onTap: () => _onThemeModeTap(2, rowCtx),
        ),
      ),
      _subhead(l10n.chooseTheme),
      _presetsGrid(settings, notifier),
    ];
  }

  List<Widget> _languageRows(BuildContext ctx, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return [
      _radioRow(
        icon: Icons.language_rounded,
        label: 'العربية',
        selected: settings.languageCode == 'ar',
        onTap: () => notifier.update((s) => s..languageCode = 'ar'),
      ),
      const SizedBox(height: 4),
      _radioRow(
        icon: Icons.language_rounded,
        label: 'English',
        selected: settings.languageCode == 'en',
        onTap: () => notifier.update((s) => s..languageCode = 'en'),
      ),
    ];
  }

  List<Widget> _timeFormatRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return [
      _radioRow(
        icon: Icons.schedule_rounded,
        label: l10n.timeFormatSystem,
        selected: settings.timeFormat == 0,
        onTap: () => notifier.update((s) => s..timeFormat = 0),
      ),
      const SizedBox(height: 4),
      _radioRow(
        icon: Icons.schedule_rounded,
        label: l10n.timeFormat24,
        selected: settings.timeFormat == 1,
        onTap: () => notifier.update((s) => s..timeFormat = 1),
      ),
      const SizedBox(height: 4),
      _radioRow(
        icon: Icons.schedule_rounded,
        label: l10n.timeFormat12,
        selected: settings.timeFormat == 2,
        onTap: () => notifier.update((s) => s..timeFormat = 2),
      ),
    ];
  }

  List<Widget> _securityButtons(AppLocalizations l10n) {
    return [
      _detailButton(
        id: 'appLock',
        icon: Icons.fingerprint_rounded,
        title: (l) => l.appLock,
        bodyBuilder: (ctx, ref) => _appLockRows(
            AppLocalizations.of(ctx), ref.watch(settingsProvider)),
      ),
      _detailButton(
        id: 'privacy',
        icon: Icons.privacy_tip_rounded,
        title: (l) => l.privacyInfo,
        bodyBuilder: (ctx, ref) => [_aboutRow(AppLocalizations.of(ctx))],
      ),
    ];
  }

  List<Widget> _appLockRows(AppLocalizations l10n, UserSettings settings) {
    final notifier = ref.read(settingsProvider.notifier);
    return [
      _toggleRow(
        icon: Icons.fingerprint_rounded,
        label: l10n.appLock,
        description: _appLockAvailable == false
            ? l10n.appLockUnavailable
            : l10n.appLockDesc,
        value: settings.appLockEnabled,
        enabled: _appLockAvailable != false,
        onChanged: (v) async {
          if (!v) {
            await notifier.update((s) => s..appLockEnabled = false);
            return;
          }
          final service = ref.read(appLockServiceProvider);
          final log = ref.read(appLogServiceProvider);
          final enrolled = await service.enrolledBiometrics();
          final enrolledNames = enrolled.map((b) => b.name).join(', ');
          log.info(
            AppLogCategory.settings,
            'App lock enable: enrolled biometrics before attempt: '
            '${enrolledNames.isEmpty ? '(none)' : enrolledNames}',
          );
          if (!await service.canUseLock()) {
            log.warn(
              AppLogCategory.settings,
              'App lock enable refused: OS reports no auth capability',
            );
            if (mounted) {
              showTopSnackBar(context, l10n.appLockUnavailable);
            }
            return;
          }
          final result = await service.authenticateDetailed(
              localizedReason: l10n.appLockAuthReason);
          if (!mounted) return;
          if (result.ok) {
            await notifier.update((s) => s..appLockEnabled = true);
            log.info(
              AppLogCategory.settings,
              'App lock enabled after OS auth',
            );
          } else {
            log.error(
              AppLogCategory.settings,
              'App lock enable failed: ${result.failure}'
              ' — ${result.detail ?? 'no exception (prompt cancelled or '
                  'failed without an error)'}; enrolled before attempt: '
              '${enrolledNames.isEmpty ? '(none)' : enrolledNames}',
            );
            showTopSnackBar(context, _appLockFailureMessage(l10n, result));
          }
        },
      ),
    ];
  }

  List<Widget> _dataButtons(AppLocalizations l10n) {
    return [
      _detailButton(
        id: 'dataManagement',
        icon: Icons.folder_copy_rounded,
        title: (l) => l.dataSection,
        bodyBuilder: _dataRows,
      ),
      _mainButton(
        id: 'updates',
        icon: Icons.system_update_rounded,
        label: l10n.updates,
        onTap: () => context.push('/updates'),
      ),
    ];
  }

  List<Widget> _supportButtons(AppLocalizations l10n) {
    return [
      _detailButton(
        id: 'about',
        icon: Icons.info_rounded,
        title: (l) => l.aboutApp,
        bodyBuilder: _aboutRows,
      ),
      _detailButton(
        id: 'developerMode',
        icon: Icons.code_rounded,
        title: (l) => l.developerMode,
        bodyBuilder: _developerRows,
      ),
    ];
  }

  List<Widget> _developerRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    return [
      _valueRow(
        icon: Icons.code_rounded,
        label: l10n.developerMode,
        value: settings.developerModeUnlocked
            ? l10n.developerModeOn
            : l10n.developerModeOff,
        onTap: _onDeveloperModeTap,
      ),
      // Developer-only diagnostics (test notifications, status
      // card, diagnostics log) — hidden until Developer Mode is
      // unlocked, exactly as before, and only inside this page.
      if (settings.developerModeUnlocked) ...[
        const SizedBox(height: 4),
        _actionRow(
          icon: Icons.notifications_active_rounded,
          label: l10n.testNotificationNow,
          onTap: () => ref.read(notificationServiceProvider).showTest(
                title: l10n.testNotificationTitle,
                body: l10n.testNotificationBody,
              ),
        ),
        _actionRow(
          icon: Icons.timer_rounded,
          label: l10n.testNotificationScheduled,
          onTap: () async {
            // v27.1: a scheduling failure must be VISIBLE — before, a
            // throw (e.g. an exact-alarm PlatformException) vanished
            // silently and the user just waited for a notification that
            // was never scheduled.
            // v27.2: the failure now shows the TECHNICAL REASON in a
            // dialog (same pattern as the v25 share-failure dialog), not
            // just a generic snackbar — and the attempt is in the
            // diagnostics log either way.
            try {
              await ref.read(notificationServiceProvider).showScheduledTest(
                    title: l10n.testNotificationTitle,
                    body: l10n.testScheduledBody,
                  );
            } catch (e) {
              if (!mounted) return;
              await _showScheduledTestFailed(e);
              return;
            }
            if (!mounted) return;
            showTopSnackBar(
              context,
              l10n.testScheduledInstructions,
              duration: const Duration(seconds: 6),
            );
          },
        ),
        const SizedBox(height: 4),
        const _NotificationStatusCard(),
        const SizedBox(height: 4),
        _actionRow(
          icon: Icons.receipt_long_rounded,
          label: l10n.diagnosticsLog,
          onTap: () => context.push('/diagnostics-log'),
        ),
      ],
    ];
  }

  List<Widget> _workPrefsRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return [
      _valueRow(
        icon: Icons.flag_rounded,
        label: l10n.weeklyOrderGoalLabel,
        value: settings.weeklyOrderGoal?.toString() ?? '–',
        onTap: () => _askNumber(
          title: l10n.weeklyOrderGoalLabel,
          initial: settings.weeklyOrderGoal?.toString() ?? '',
          onDone: (v) =>
              notifier.update((s) => s..weeklyOrderGoal = v?.toInt()),
        ),
      ),
      const SizedBox(height: 4),
      _valueRow(
        icon: Icons.schedule_rounded,
        label: l10n.weeklyHoursGoalLabel,
        value: settings.weeklyWorkHoursGoal?.toString() ?? '–',
        onTap: () => _askNumber(
          title: l10n.weeklyHoursGoalLabel,
          initial: settings.weeklyWorkHoursGoal?.toString() ?? '',
          decimal: true,
          onDone: (v) => notifier.update((s) => s..weeklyWorkHoursGoal = v),
        ),
      ),
      const SizedBox(height: 4),
      _valueRow(
        icon: Icons.coffee_rounded,
        label: l10n.defaultBreakLabel,
        value: '${settings.defaultBreakDurationMinutes}',
        onTap: () => _askNumber(
          title: l10n.defaultBreakLabel,
          initial: settings.defaultBreakDurationMinutes.toString(),
          onDone: (v) => notifier
              .update((s) => s..defaultBreakDurationMinutes = v?.toInt() ?? 30),
        ),
      ),
    ];
  }

  List<Widget> _salaryRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    // v27.40: per-order pricing — the order price comes from
    // time-of-day periods instead of the fixed order price, and
    // there is no daily fixed pay. Bonuses apply on top in both
    // modes, exactly as before.
    final perOrderPricing = settings.perOrderPricingEnabled;
    final periods = settings.orderPricePeriods;
    return [
      _toggleRow(
        icon: Icons.schedule_rounded,
        label: l10n.perOrderPricing,
        description: l10n.perOrderPricingDesc,
        value: perOrderPricing,
        onChanged: (v) async {
          await notifier.update((s) => s..perOrderPricingEnabled = v);
          ref.read(appLogServiceProvider).info(
                AppLogCategory.settings,
                'Per-order pricing -> ${v ? 'ON' : 'OFF'} '
                '(order price from time-of-day periods, '
                'no daily fixed pay)',
              );
        },
      ),
      const SizedBox(height: 4),
      // v27.40: returned/cancelled orders count toward pay like
      // normal orders — off by default. This MUST go through the
      // service (it re-balances every stored day total); a plain
      // settings write would leave the totals stale.
      _toggleRow(
        icon: Icons.undo_rounded,
        label: l10n.countReturnedAsNormal,
        description: l10n.countReturnedAsNormalDesc,
        value: settings.countReturnedAsNormal,
        onChanged: (v) async {
          await ref.read(databaseServiceProvider).setCountReturnedAsNormal(v);
          ref.read(appLogServiceProvider).info(
                AppLogCategory.settings,
                'Count returned/cancelled as normal -> '
                '${v ? 'ON' : 'OFF'} (day totals re-balanced)',
              );
          bumpDataVersion(ref);
        },
      ),
      const SizedBox(height: 4),
      if (perOrderPricing) ...[
        for (var i = 0; i < periods.length; i++) ...[
          _pricePeriodRow(ctx, ref, periods, i),
          const SizedBox(height: 4),
        ],
        _actionRow(
          icon: Icons.add_rounded,
          label: l10n.addPricePeriod,
          onTap: () => _editOrderPricePeriod(null),
        ),
      ] else ...[
        _valueRow(
          icon: Icons.payments_rounded,
          label: l10n.orderPriceLabel,
          value: settings.orderPrice?.toString() ?? '–',
          onTap: () => _askNumber(
            title: l10n.orderPriceLabel,
            initial: settings.orderPrice?.toString() ?? '',
            decimal: true,
            onDone: (v) => notifier.update((s) => s..orderPrice = v),
          ),
        ),
        const SizedBox(height: 4),
        _valueRow(
          icon: Icons.wallet_rounded,
          label: l10n.dailyFixedLabel,
          value: settings.dailyFixedPay?.toString() ?? '–',
          onTap: () => _askNumber(
            title: l10n.dailyFixedLabel,
            initial: settings.dailyFixedPay?.toString() ?? '',
            decimal: true,
            onDone: (v) => notifier.update((s) => s..dailyFixedPay = v),
          ),
        ),
        const SizedBox(height: 4),
      ],
      // v27.5: distance bonus — global default toggle
      // (a week can override it on the report screen)
      // plus the three editable tiers.
      _toggleRow(
        icon: Icons.route_rounded,
        label: l10n.distanceBonusLabel,
        value: settings.distanceBonusEnabled,
        onChanged: (v) async {
          // v27.17: enabling opens a distance period
          // from THIS INSTANT; disabling closes it at
          // this instant. Orders created before now
          // keep the old state — even same-day ones.
          final toggleAt = DateTime.now().millisecondsSinceEpoch;
          await notifier.update((s) {
            s.applyDistanceToggle(v, toggleAt);
            return s;
          });
          ref.read(appLogServiceProvider).info(
                AppLogCategory.settings,
                'Distance bonus -> ${v ? 'ON' : 'OFF'} '
                '(effective at $toggleAt; orders '
                'created before now keep their period)',
              );
        },
      ),
      if (settings.distanceBonusEnabled)
        for (var i = 0; i < 3; i++) ...[
          const SizedBox(height: 4),
          _valueRow(
            icon: Icons.toll_rounded,
            label: l10n.distanceBonusTier(i + 1),
            value:
                '${_fmtNum(settings.distanceBonusTiers[i].fromKm)}+ ${l10n.kmUnit} • ${formatMoney(settings.distanceBonusTiers[i].bonusEgp)} ${l10n.egpUnit}',
            onTap: () => _editDistanceBonusTier(i),
          ),
        ],
      const SizedBox(height: 4),
      // v27.6: flat bonus on every counted order — a
      // plain amount (0 / empty = off), independent of
      // the distance-bonus tiers and toggles.
      _valueRow(
        icon: Icons.paid_rounded,
        label: l10n.flatOrderBonusLabel,
        value: settings.flatOrderBonusEgp > 0
            ? '${formatMoney(settings.flatOrderBonusEgp)} ${l10n.egpUnit}'
            : l10n.extraBonusNone,
        onTap: () => _askNumber(
          title: l10n.flatOrderBonusLabel,
          initial: settings.flatOrderBonusEgp > 0
              ? _fmtNum(settings.flatOrderBonusEgp)
              : '',
          decimal: true,
          onDone: (v) async {
            final amount = (v == null || v < 0) ? 0.0 : v;
            // v27.17: setting/deleting the flat bonus
            // opens/closes a period at THIS INSTANT —
            // orders created before now keep whatever
            // was active at their own moment (even
            // same-day ones), orders created from now
            // on get the new value (or 0 after a
            // deletion).
            final flatAt = DateTime.now().millisecondsSinceEpoch;
            await notifier.update((s) {
              s.applyFlatBonus(amount, flatAt);
              return s;
            });
            ref.read(appLogServiceProvider).info(
                  AppLogCategory.settings,
                  'Flat order bonus -> $amount EGP per '
                  'counted order (effective at $flatAt; '
                  'orders created before now keep '
                  'their period)',
                );
          },
        ),
      ),
    ];
  }

  List<Widget> _dataRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final db = ref.watch(databaseServiceProvider);
    final counts = db.recordCounts();
    return [
      _actionRow(
        icon: Icons.download_rounded,
        tactile: true,
        label: l10n.exportRecordsCsv,
        onTap: _exportCsv,
      ),
      const SizedBox(height: 4),
      _actionRow(
        icon: Icons.backup_rounded,
        tactile: true,
        label: l10n.backupData,
        onTap: _backup,
      ),
      const SizedBox(height: 4),
      _actionRow(
        icon: Icons.restore_rounded,
        tactile: true,
        label: l10n.restoreBackup,
        onTap: _restore,
      ),
      const SizedBox(height: 4),
      _infoRow(
        icon: Icons.folder_copy_rounded,
        label: l10n.recordCounts,
        value:
            '${counts['schedules']}/${counts['orderRecords']}/${counts['sessions']}',
      ),
      const SizedBox(height: 4),
      _actionRow(
        icon: Icons.delete_forever_rounded,
        tactile: true,
        label: l10n.clearAllData,
        destructive: true,
        onTap: _clearAll,
      ),
    ];
  }

  List<Widget> _aboutRows(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    return [
      _infoRow(
        icon: Icons.info_rounded,
        label: l10n.aboutApp,
        value: _versionValue(l10n),
      ),
      const SizedBox(height: 4),
      _infoRow(
        icon: Icons.brush_rounded,
        label: l10n.designedBy,
        value: l10n.designerName,
        wrapValue: true,
      ),
      const SizedBox(height: 4),
      _valueRow(
        icon: Icons.email_rounded,
        tactile: true,
        label: l10n.emailLabel,
        value: _supportEmail,
        onTap: _openSupportEmail,
      ),
      const SizedBox(height: 4),
      _infoRow(
        icon: Icons.phone_rounded,
        label: l10n.contactLabel,
        value: '01557887719',
      ),
      const SizedBox(height: 8),
      _actionRow(
        label: l10n.callUs,
        icon: Icons.call_rounded,
        onTap: () => launchUrl(Uri.parse('tel:01557887719')),
      ),
      const SizedBox(height: 4),
      // v27.20: portfolio website row.
      _valueRow(
        icon: Icons.language_rounded,
        label: l10n.portfolioWebsite,
        value: 'mohamed5946.github.io/portfolio',
        onTap: _openPortfolioWebsite,
      ),
      // Privacy note lives ONLY in الأمان والخصوصية now.
    ];
  }

  // ── بطاقة إعداد الحساب (أول مرة) ───────────────────────────

  Widget _setupCard(AppLocalizations l10n, UserSettings settings) {
    return _innerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _section(l10n.profileSetup),
          Center(child: _photoCircle(settings, radius: 40)),
          const SizedBox(height: 10),
          TextField(
            controller: _setupNameCtrl,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.fullName,
              hintText: l10n.tapToAddPhoto,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(GlassTokens.radiusS),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GlassButton(
            label: l10n.save,
            icon: Icons.check_rounded,
            onPressed: () async {
              final name = _setupNameCtrl.text.trim();
              await ref.read(settingsProvider.notifier).update(
                    (s) => s..displayName = name,
                  );
              if (mounted) {
                showTopSnackBar(context, l10n.done);
              }
            },
          ),
        ],
      ),
    );
  }

  // ── بطاقة الهوية ───────────────────────────────────────────

  Widget _identityCard(AppLocalizations l10n, UserSettings settings) {
    return _innerCard(
      child: Row(
        children: [
          _photoCircle(settings, radius: 44),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _nameCtrl,
                  focusNode: _nameFocus,
                  textInputAction: TextInputAction.done,
                  onChanged: _onNameChanged,
                  onSubmitted: (_) => _flushNameSave(),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    labelText: l10n.fullName,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    border: InputBorder.none,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: LiquidPalette.primaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(GlassTokens.radiusS),
                  ),
                  child: Text(
                    l10n.driverRole,
                    style: const TextStyle(
                      color: LiquidPalette.primaryBlue,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tappable photo circle: saved photo (FileImage) when present, else the
  /// first letter of the name. Dark ring is near-black (#1C1C1E-based), not
  /// navy — per the dark dashboard mockup.
  Widget _photoCircle(UserSettings settings, {double radius = 44}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = settings.displayName.trim();
    final initial = name.isNotEmpty ? name.characters.first : 'م';
    final path = settings.photoPath;
    final file = path.isNotEmpty ? File(path) : null;
    final hasPhoto = file != null && file.existsSync();

    Widget circle = Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : LiquidPalette.glassTint,
        border: Border.all(
          color: LiquidPalette.primaryBlue.withValues(alpha: 0.5),
          width: 2,
        ),
        image: hasPhoto
            ? DecorationImage(image: FileImage(file), fit: BoxFit.cover)
            : null,
      ),
      child: hasPhoto
          ? null
          : Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: radius * 0.8,
                  fontWeight: FontWeight.w800,
                  color: LiquidPalette.primaryBlue,
                ),
              ),
            ),
    );

    if (_pickingPhoto) {
      circle = Stack(
        alignment: Alignment.center,
        children: [
          circle,
          // v21: real staged progress, not a looping fake.
          DeliveryLoadingBar(
              width: 120, trackHeight: 5, progress: _photoProgress),
        ],
      );
    }

    return Stack(
      alignment: Alignment.bottomRight,
      children: [
        Pressable(
          onTap: _pickPhoto,
          borderRadius: BorderRadius.circular(radius * 2),
          child: Tooltip(
            message: AppLocalizations.of(context).changePhoto,
            child: circle,
          ),
        ),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: LiquidPalette.brandGradient,
            ),
            border: Border.all(
              color: isDark ? LiquidPalette.darkSurface : Colors.white,
              width: 2,
            ),
          ),
          child: const Icon(Icons.camera_alt_rounded,
              size: 14, color: Colors.white),
        ),
      ],
    );
  }

  // ── صفوف الإشعارات والتذكيرات ───────────────────────────────
  //
  // Order: master switch, daily/weekly/shift-end reminders with the
  // ONE daily time row (a second row used to edit the same fields),
  // religious reminders, then reminder-delivery health fixes.
  // App lock moved to الأمان والخصوصية; developer diagnostics
  // moved to الدعم والتشخيص.

  List<Widget> _notificationRows({
    required AppLocalizations l10n,
    required UserSettings settings,
    required SettingsNotifier notifier,
    required TimeOfDay dailyTime,
  }) {
    return [
      _toggleRow(
        icon: Icons.notifications_rounded,
        tactile: true,
        label: l10n.notificationsEnabled,
        value: settings.notificationsEnabled,
        onChanged: (v) async {
          if (v) {
            try {
              final ok = await ref
                  .read(notificationServiceProvider)
                  .requestPermission();
              if (!mounted) return;
              if (!ok) {
                showTopSnackBar(context, l10n.notificationPermissionNeeded);
              }
            } catch (_) {}
          }
          await notifier.update((s) => s..notificationsEnabled = v);
        },
      ),
      const SizedBox(height: 4),
      _toggleRow(
        icon: Icons.notifications_none_rounded,
        label: l10n.endOfDayNotif,
        value: settings.dailyReminderEnabled,
        onChanged: (v) => _setReminder(v, daily: true),
      ),
      const SizedBox(height: 4),
      _timeRow2(
        tactile: true,
        label: l10n.dailyReminderTime,
        time: dailyTime,
        onTap: () => _pickTime(
          initial: dailyTime,
          onPick: (t) => notifier.update((s) => s
            ..dailyReminderHour = t.hour
            ..dailyReminderMinute = t.minute),
        ),
      ),
      const SizedBox(height: 4),
      _toggleRow(
        icon: Icons.history_rounded,
        label: l10n.weeklyScheduleNotif,
        value: settings.scheduleReminderEnabled,
        onChanged: (v) => _setReminder(v, daily: false),
      ),
      const SizedBox(height: 4),
      _toggleRow(
        icon: Icons.alarm_rounded,
        label: l10n.shiftEndReminder,
        description: l10n.shiftEndReminderDesc,
        value: settings.shiftEndReminderEnabled,
        onChanged: _setShiftEndReminder,
      ),
      ..._religiousReminderRows(l10n, settings, notifier),
      // v27: reminder-delivery health (exact alarm + battery
      // exemption). NOT developer-gated: these rows are user fixes,
      // shown to everyone only when action is needed.
      const _ReminderHealthRows(),
    ];
  }

  /// Religious reminders settings, wired to
  /// [ReligiousReminderSettings] and persisted in UserSettings
  /// fields 57-62 through the normal settings store. Every control
  /// writes through immediately; pause/resume set/clear the stored
  /// deadline the scheduler checks.
  List<Widget> _religiousReminderRows(
      AppLocalizations l10n, UserSettings settings, SettingsNotifier notifier) {
    final model = ReligiousReminderSettings(
      enabled: settings.religiousRemindersEnabled,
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
    );
    final paused = model.isPausedAt(DateTime.now());
    Future<void> save(ReligiousReminderSettings next) async {
      await notifier.update((s) => s
        ..religiousRemindersEnabled = next.enabled
        ..religiousReminderIntervalMinutes = next.intervalMinutes
        ..religiousReminderContentType = next.contentType.index
        ..religiousReminderSound = next.sound
        ..religiousReminderVibration = next.vibration
        ..religiousReminderPausedUntilMillis =
            next.pausedUntil?.millisecondsSinceEpoch ?? 0);
      ref.read(appLogServiceProvider).info(
            AppLogCategory.settings,
            'Religious reminders -> enabled=${next.enabled} '
            'interval=${next.intervalMinutes}m '
            'type=${next.contentType.name} sound=${next.sound} '
            'vibration=${next.vibration} '
            'pausedUntil=${next.pausedUntil?.toIso8601String() ?? 'none'}',
          );
    }

    return [
      _toggleRow(
        key: const ValueKey('religiousEnabledToggle'),
        icon: Icons.auto_awesome_rounded,
        label: l10n.religiousReminders,
        description: l10n.religiousRemindersDesc,
        value: model.enabled,
        onChanged: (v) async {
          if (v) {
            try {
              final ok = await ref
                  .read(notificationServiceProvider)
                  .requestPermission();
              if (!mounted) return;
              if (!ok) {
                showTopSnackBar(context, l10n.notificationPermissionNeeded);
              }
            } catch (_) {}
          }
          await save(model.copyWith(enabled: v));
        },
      ),
      if (model.enabled) ...[
        _subhead(l10n.religiousReminderInterval),
        for (final minutes in [30, 60, 120, 0])
          _radioRow(
            key: ValueKey('religiousInterval-$minutes'),
            icon: Icons.timer_rounded,
            label: switch (minutes) {
              0 => l10n.religiousReminderOff,
              30 => l10n.religiousReminderEvery30,
              120 => l10n.religiousReminderEvery120,
              _ => l10n.religiousReminderEvery60,
            },
            selected: model.intervalMinutes == minutes,
            onTap: () => save(model.copyWith(intervalMinutes: minutes)),
          ),
        _subhead(l10n.religiousReminderContent),
        for (final type in ReminderContentType.values)
          _radioRow(
            key: ValueKey('religiousContent-${type.name}'),
            icon: Icons.menu_book_rounded,
            label: switch (type) {
              ReminderContentType.salawat => l10n.religiousContentSalawat,
              ReminderContentType.istighfar => l10n.religiousContentIstighfar,
              ReminderContentType.dhikr => l10n.religiousContentDhikr,
              ReminderContentType.hadith => l10n.religiousContentHadith,
              ReminderContentType.all => l10n.religiousContentAll,
            },
            selected: model.contentType == type,
            onTap: () => save(model.copyWith(contentType: type)),
          ),
        const SizedBox(height: 4),
        _toggleRow(
          key: const ValueKey('religiousSoundToggle'),
          icon: Icons.volume_up_rounded,
          label: l10n.religiousReminderSound,
          value: model.sound,
          onChanged: (v) => save(model.copyWith(sound: v)),
        ),
        _toggleRow(
          key: const ValueKey('religiousVibrationToggle'),
          icon: Icons.vibration_rounded,
          label: l10n.religiousReminderVibration,
          value: model.vibration,
          onChanged: (v) => save(model.copyWith(vibration: v)),
        ),
        const SizedBox(height: 4),
        if (paused) ...[
          _infoRow(
            icon: Icons.pause_circle_rounded,
            label: l10n.religiousReminderPaused,
            value: TimeOfDay.fromDateTime(model.pausedUntil!).format(context),
          ),
          _actionRow(
            icon: Icons.play_circle_rounded,
            label: l10n.religiousReminderResume,
            onTap: () => save(model.copyWith(clearPausedUntil: true)),
          ),
        ] else ...[
          _subhead(l10n.religiousReminderPause),
          _actionRow(
            icon: Icons.work_off_rounded,
            label: l10n.religiousReminderPauseShift,
            onTap: () {
              final now = DateTime.now();
              final db = ref.read(databaseServiceProvider);
              DateTime? end;
              for (final offset in [-1, 0, 1]) {
                final day = DateTime(now.year, now.month, now.day + offset);
                final key =
                    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                final sched = db
                    .scheduleForWeek(day)
                    ?.dailySchedules
                    .where((d) => d.dateKey == key)
                    .firstOrNull;
                if (sched == null || !sched.isWorkingDay) continue;
                final window = shiftWindowFor(
                    day: day,
                    startMinutes: sched.startMinutes,
                    endMinutes: sched.endMinutes);
                if (window.end.isAfter(now) &&
                    (end == null || window.end.isBefore(end))) {
                  end = window.end;
                }
              }
              save(model.copyWith(
                  pausedUntil: end ??
                      DateTime(now.year, now.month, now.day, 23, 59, 59)));
            },
          ),
          _actionRow(
            icon: Icons.pause_circle_rounded,
            label: l10n.religiousReminderPause1h,
            onTap: () => save(model.copyWith(
                pausedUntil: DateTime.now().add(const Duration(hours: 1)))),
          ),
          _actionRow(
            icon: Icons.bedtime_rounded,
            label: l10n.religiousReminderPauseToday,
            onTap: () {
              final now = DateTime.now();
              save(model.copyWith(
                  pausedUntil:
                      DateTime(now.year, now.month, now.day, 23, 59, 59)));
            },
          ),
        ],
      ],
    ];
  }

  /// v27.4: support email shown under the designer credit in the
  /// About section and the help sheet.
  static const String _supportEmail = 'ma4670156@gmail.com';

  /// v27.20: Mohamed's public portfolio website.
  static const String _portfolioUrl =
      'https://mohamed5946.github.io/portfolio/';

  /// Opens the portfolio website in the browser; when no browser can
  /// take the link, copies the URL and confirms with the top
  /// snackbar — no dead end, same pattern as [_openSupportEmail].
  Future<void> _openPortfolioWebsite() async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(_portfolioUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      ok = false;
    }
    if (ok || !mounted) return;
    await Clipboard.setData(const ClipboardData(text: _portfolioUrl));
    if (!mounted) return;
    showTopSnackBar(context, AppLocalizations.of(context).copied);
  }

  /// Opens the mail app for the support email; when no mail app can
  /// take the mailto: link, copies the address and confirms with the
  /// top snackbar — no dead end.
  Future<void> _openSupportEmail() async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse('mailto:$_supportEmail'));
    } catch (_) {
      ok = false;
    }
    if (ok || !mounted) return;
    await Clipboard.setData(const ClipboardData(text: _supportEmail));
    if (!mounted) return;
    showTopSnackBar(context, AppLocalizations.of(context).copied);
  }

  /// v27.4: the نسخة المطور entry — the lock for every diagnostics
  /// tool. Locked: ask for the password (asked ONCE; the unlocked
  /// flag persists in settings across restarts). Unlocked: offer to
  /// turn it back off. Both outcomes land in the diagnostics log
  /// (settings category) — the entered value never does.
  Future<void> _onDeveloperModeTap() async {
    final l10n = AppLocalizations.of(context);
    final log = ref.read(appLogServiceProvider);
    final notifier = ref.read(settingsProvider.notifier);
    if (ref.read(settingsProvider).developerModeUnlocked) {
      final off = await showDialog<bool>(
        context: context,
        builder: (ctx) => GlassAlertDialog(
          title: Text(l10n.developerDisableTitle),
          content: Text(l10n.developerDisableBody),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel)),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.developerDisable)),
          ],
        ),
      );
      if (off != true) return;
      await notifier.update((s) => s..developerModeUnlocked = false);
      log.info(AppLogCategory.settings, 'Developer mode turned OFF');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeveloperPasswordDialog(log: log),
    );
    if (ok != true) return;
    await notifier.update((s) => s..developerModeUnlocked = true);
    log.info(AppLogCategory.settings, 'Developer mode unlocked');
  }

  /// v27.2: scheduled-test failure dialog — Arabic explanation plus
  /// the raw technical reason in selectable text (mirrors the v25
  /// share-failure dialog), so the exact device exception can be read
  /// or screenshotted instead of guessed.
  Future<void> _showScheduledTestFailed(Object error) async {
    final l10n = AppLocalizations.of(context);
    final reason = formatLogError(error);
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final text = Theme.of(ctx).textTheme;
        return GlassAlertDialog(
          title: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: scheme.error, size: 28),
              const SizedBox(width: 10),
              Expanded(child: Text(l10n.testScheduledFailedTitle)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.testScheduledFailed, style: text.bodyMedium),
              const SizedBox(height: 12),
              Text(
                l10n.technicalReason,
                style: text.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  reason,
                  style: text.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.ok),
            ),
          ],
        );
      },
    );
  }

  // ── شبكة الـ 10 ثيمات ──────────────────────────────────────

  Widget _presetsGrid(UserSettings settings, SettingsNotifier notifier) {
    return _innerCard(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 12,
          crossAxisSpacing: 8,
          mainAxisExtent: 112,
        ),
        itemCount: AppThemePreset.all.length,
        itemBuilder: (ctx, i) {
          final preset = AppThemePreset.all[i];
          final selected = settings.themePreset == preset.id;
          final scheme = Theme.of(ctx).colorScheme;
          final text = Theme.of(ctx).textTheme;
          return GestureDetector(
            onTap: () => notifier.update((s) => s..themePreset = preset.id),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        preset.auroraDark[0],
                        preset.auroraDark[1],
                        preset.auroraDark[3],
                      ],
                    ),
                    border: Border.all(
                      color: selected
                          ? scheme.primary
                          : Colors.white.withValues(alpha: 0.25),
                      width: selected ? 3 : 1.5,
                    ),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.4),
                              blurRadius: 10,
                            )
                          ]
                        : null,
                  ),
                  child: selected
                      ? const Icon(Icons.check_rounded,
                          color: Colors.white, size: 22)
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  preset.name(settings.languageCode),
                  style: text.bodySmall?.copyWith(
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w400,
                    fontSize: 11,
                  ),
                  textAlign: TextAlign.center,
                  softWrap: true,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Row builders (mockup menu identity) ──────────────────────

  Widget _section(String title) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
    );
  }

  TextStyle? _innerLabelStyle({Color? color}) =>
      Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
            height: 1.25,
          );

  TextStyle? _innerDescriptionStyle() =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
            height: 1.35,
          );

  Widget _labelAndDescription(String label, String? description,
      {Color? labelColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, softWrap: true, style: _innerLabelStyle(color: labelColor)),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(description, softWrap: true, style: _innerDescriptionStyle()),
        ],
      ],
    );
  }

  /// Existing radio-button card: icon + full label, radio at the end.
  Widget _radioRow({
    Key? key,
    required IconData icon,
    required String label,
    String? description,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return _innerCard(
      key: key,
      selected: selected,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(child: _labelAndDescription(label, description)),
          const SizedBox(width: 12),
          _radioDot(selected),
        ],
      ),
    );
  }

  Widget _radioDot(bool selected) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? LiquidPalette.primaryBlue : Colors.transparent,
        border: Border.all(
          color: selected
              ? LiquidPalette.primaryBlue
              : scheme.outline.withValues(alpha: 0.6),
          width: 2,
        ),
      ),
      child: selected
          ? const Center(
              child: SizedBox(
                width: 8,
                height: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: Colors.white),
                ),
              ),
            )
          : null,
    );
  }

  /// Existing toggle card. The whole card is tappable and the
  /// control itself remains the platform/iOS-style adaptive switch.
  Widget _toggleRow({
    Key? key,
    required IconData icon,
    bool tactile = false,
    required String label,
    String? description,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool enabled = true,
  }) {
    return _innerCard(
      key: key,
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(
        children: [
          if (tactile)
            TactileIconChip(icon: icon)
          else
            Icon(icon, color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(child: _labelAndDescription(label, description)),
          const SizedBox(width: 12),
          Switch.adaptive(value: value, onChanged: enabled ? onChanged : null),
        ],
      ),
    );
  }

  /// Time setting in the same inner-card shape.
  Widget _timeRow2({
    bool tactile = false,
    required String label,
    required TimeOfDay time,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return _innerCard(
      onTap: onTap,
      child: Row(
        children: [
          if (tactile)
            const TactileIconChip(icon: Icons.schedule_rounded)
          else
            const Icon(Icons.schedule_rounded,
                color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(
              child: Text(label, softWrap: true, style: _innerLabelStyle())),
          const SizedBox(width: 12),
          Text(
            time.format(context),
            softWrap: true,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: scheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }

  /// Menu card: icon + full label, chevron at the end.
  Widget _menuRow({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return _innerCard(
      key: key,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(
              child: Text(label, softWrap: true, style: _innerLabelStyle())),
          const SizedBox(width: 12),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: scheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }

  /// Label/value content for a value or information card.
  ///
  /// Short pairs keep the existing split layout: label at the start
  /// edge and value at the end edge. If either side is too long for
  /// that layout at the current width/text scale, the value moves
  /// below the label instead. Both texts always wrap in full; this
  /// is what prevents the old squeezed/ellipsised Arabic labels.
  Widget _labelValue({required String label, required String value}) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = _innerLabelStyle();
    final valueStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: scheme.onSurface.withValues(alpha: 0.72),
        );
    final labelText = Text(label, softWrap: true, style: labelStyle);
    final valueText = Text(value, softWrap: true, style: valueStyle);

    return LayoutBuilder(
      builder: (context, constraints) {
        double measure(String text, TextStyle? style) {
          final painter = TextPainter(
            text: TextSpan(
              text: text,
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          return painter.width;
        }

        final fitsSplit = constraints.hasBoundedWidth &&
            measure(label, labelStyle) + 12 + measure(value, valueStyle) <=
                constraints.maxWidth;
        if (fitsSplit) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: labelText),
              const SizedBox(width: 12),
              Text(
                value,
                softWrap: true,
                textAlign: TextAlign.end,
                style: valueStyle,
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            labelText,
            const SizedBox(height: 3),
            valueText,
          ],
        );
      },
    );
  }

  /// Value card in the existing inner-card shape.
  Widget _valueRow({
    required IconData icon,
    bool tactile = false,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return _innerCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tactile)
            TactileIconChip(icon: icon)
          else
            Icon(icon, color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(child: _labelValue(label: label, value: value)),
          const SizedBox(width: 12),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: scheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }

  /// Action card in the same shape; destructive actions keep the
  /// error colour on icon, label and card border.
  Widget _actionRow({
    required IconData icon,
    bool tactile = false,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : LiquidPalette.primaryBlue;
    return _innerCard(
      destructive: destructive,
      onTap: onTap,
      child: Row(
        children: [
          if (tactile)
            TactileIconChip(icon: icon, color: color)
          else
            Icon(icon, color: color, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label,
                softWrap: true,
                style:
                    _innerLabelStyle(color: destructive ? scheme.error : null)),
          ),
          const SizedBox(width: 12),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: destructive
                ? scheme.error.withValues(alpha: 0.7)
                : scheme.onSurface.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }

  /// Static information card. [wrapValue] is retained for call-site
  /// compatibility; label/value now use [_labelValue], so short
  /// pairs stay split and long pairs stack without truncation.
  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    bool wrapValue = false,
  }) {
    return _innerCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(child: _labelValue(label: label, value: value)),
        ],
      ),
    );
  }

  Widget _aboutRow(AppLocalizations l10n) {
    return _innerCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.privacy_tip_rounded,
              color: LiquidPalette.primaryBlue, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: _labelAndDescription(l10n.privacyInfo, l10n.privacyBody),
          ),
        ],
      ),
    );
  }
}

/// Large outer card for one settings domain. It is a soft raised
/// translucent shell in both themes; the buttons inside retain the
/// exact raised inner-card shape from Mohamed's screenshot.
class SettingsGroupCard extends StatelessWidget {
  const SettingsGroupCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF1B2942), Color(0xFF121D2E)]
              : const [Color(0xE6FFFFFF), Color(0xBFEAF3FF)],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.13)
              : const Color(0xFFDBEAFE),
        ),
        boxShadow: [
          BoxShadow(
            color:
                const Color(0xFF2563EB).withValues(alpha: dark ? 0.16 : 0.10),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: dark ? 0.03 : 0.85),
            blurRadius: 10,
            offset: const Offset(-3, -3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
        child: child,
      ),
    );
  }
}

/// One main button's own page: the button name above its inner
/// settings, inside the same large outer card as the main-page
/// groups. Pushed inside the profile branch, so the floating
/// bottom nav stays visible and the scroll area clears it.
class SettingsDetailPage extends ConsumerWidget {
  const SettingsDetailPage({
    super.key,
    required this.title,
    required this.bodyBuilder,
  });

  final String Function(AppLocalizations) title;
  final List<Widget> Function(BuildContext, WidgetRef) bodyBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = title(l10n);
    return GlassScaffold(
      appBar: AppBar(title: Text(name)),
      body: SafeArea(
        child: SingleChildScrollView(
          key: const ValueKey('settingsDetailScroll'),
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + GlassTokens.navClearanceOf(context)),
          child: SettingsGroupCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    name,
                    softWrap: true,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 14),
                ...bodyBuilder(context, ref),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Automatic-navigation choices live on their own page, opened by the
/// independent Automatic navigation button in التوصيل والموقع. This
/// keeps the settings list as grouped buttons, exactly as confirmed.
class AutomaticNavigationSettingsPage extends ConsumerWidget {
  const AutomaticNavigationSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    Widget option({
      required IconData icon,
      required String label,
      String? description,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return SettingsInnerCard(
        selected: selected,
        onTap: onTap,
        child: Row(
          children: [
            TactileIconChip(icon: icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      softWrap: true,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  if (description != null) ...[
                    const SizedBox(height: 4),
                    Text(description,
                        softWrap: true,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: LiquidPalette.primaryBlue,
            ),
          ],
        ),
      );
    }

    return GlassScaffold(
      appBar: AppBar(title: Text(l10n.autoNavSection)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, 16 + GlassTokens.navClearanceOf(context)),
          child: SettingsGroupCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.autoNavSection,
                    softWrap: true,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                option(
                  icon: Icons.navigation_rounded,
                  label: l10n.autoNavInApp,
                  selected: settings.autoNavMode == 0,
                  onTap: () => notifier.update((s) => s..autoNavMode = 0),
                ),
                option(
                  icon: Icons.map_rounded,
                  label: l10n.autoNavGoogleMaps,
                  description: l10n.autoNavGoogleMapsDesc,
                  selected: settings.autoNavMode == 1,
                  onTap: () => notifier.update((s) => s..autoNavMode = 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The existing setting-button card shape from Mohamed's field
/// screenshot: a soft, raised, rounded card with the icon and full
/// label inside. Related cards sit under each other inside one
/// large outer group card; this widget never truncates its child.
class SettingsInnerCard extends StatelessWidget {
  const SettingsInnerCard({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.destructive = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = destructive
        ? scheme.error.withValues(alpha: 0.45)
        : selected
            ? LiquidPalette.primaryBlue.withValues(alpha: 0.75)
            : scheme.outline.withValues(alpha: isDark ? 0.28 : 0.16);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: child,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF1C283C), Color(0xFF141E2E)]
                : const [Color(0xFFFFFFFF), Color(0xFFEFF5FF)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor, width: selected ? 1.6 : 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: onTap == null
            ? content
            : Pressable(
                onTap: onTap,
                borderRadius: BorderRadius.circular(24),
                child: content,
              ),
      ),
    );
  }
}

/// v27: reminder-delivery health rows, shown inside the notifications
/// settings. Two silent killers of scheduled reminders are surfaced
/// ONLY when they need action:
///
/// - Exact-alarm permission denied (Android 12+): reminders fall back
///   to inexact scheduling and can drift late.
/// - Battery optimization not exempt: aggressive OEM battery managers
///   (Infinix XOS etc.) defer or kill reminder alarms outright.
///
/// State is re-checked whenever the app resumes, so returning from the
/// system permission screens refreshes the rows immediately.
class _ReminderHealthRows extends ConsumerStatefulWidget {
  const _ReminderHealthRows();

  @override
  ConsumerState<_ReminderHealthRows> createState() =>
      _ReminderHealthRowsState();
}

class _ReminderHealthRowsState extends ConsumerState<_ReminderHealthRows>
    with WidgetsBindingObserver {
  bool? _exactOk;
  bool? _batteryOk;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final svc = ref.read(notificationServiceProvider);
    final exact = await svc.canScheduleExactNotifications();
    final battery = await BatteryOptimization.isIgnoring();
    if (!mounted) return;
    setState(() {
      _exactOk = exact;
      _batteryOk = battery;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final issues = <Widget>[];
    if (_exactOk == false) {
      issues.add(_issueCard(
        icon: Icons.alarm_off_rounded,
        title: l10n.exactAlarmOffTitle,
        desc: l10n.exactAlarmOffDesc,
        actionLabel: l10n.enableAction,
        onAction: () async {
          await ref
              .read(notificationServiceProvider)
              .requestExactAlarmPermission();
          await _check();
        },
      ));
    }
    if (_batteryOk == false) {
      issues.add(_issueCard(
        icon: Icons.battery_saver_rounded,
        title: l10n.batteryExemptTitle,
        desc: l10n.batteryExemptDesc,
        actionLabel: l10n.enableAction,
        onAction: () async {
          await BatteryOptimization.requestIgnore();
          await _check();
        },
      ));
    }
    if (issues.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        for (var i = 0; i < issues.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          issues[i],
        ],
      ],
    );
  }

  Widget _issueCard({
    required IconData icon,
    required String title,
    required String desc,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    const warn = Color(0xFFD97706);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: warn.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: warn.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, size: 20, color: warn),
              const SizedBox(width: 8),
              Icon(icon, size: 18, color: warn),
              const SizedBox(width: 6),
              Expanded(
                child: Text(title,
                    style:
                        text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(desc,
              style: text.bodySmall
                  ?.copyWith(color: scheme.onSurface.withValues(alpha: 0.7))),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// v27.4: password prompt for Developer Mode. Wrong entries show an
/// inline error and stay in the dialog (and land in the diagnostics
/// log WITHOUT the entered value); a correct entry pops with `true`.
///
/// v27.23: glassy OTP entry (video style) — same gate value and
/// numeric entry as before, only the UI changed: digit boxes, a
/// spinning-circle transition, green success only after a match, red
/// error + full restart on a wrong code. The cancel path is unchanged.
class _DeveloperPasswordDialog extends StatelessWidget {
  const _DeveloperPasswordDialog({required this.log});

  final AppLogService log;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // v27.41: dark glass body (was opaque navy). darkSurface keeps
    // the white-on-dark OTP design readable in the light theme too.
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: Glass(
        blur: true,
        radius: GlassTokens.radiusDialog,
        tint: const Color(0xFF0B1220),
        darkSurface: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: GlassOtpEntry(
            expectedCode: DeveloperMode.password,
            title: l10n.developerPasswordTitle,
            hint: l10n.developerPasswordHint,
            verifyLabel: l10n.developerUnlock,
            errorLabel: l10n.developerPasswordError,
            successLabel: l10n.otpVerified,
            onVerified: () => Navigator.pop(context, true),
            onWrongAttempt: () => log.warn(
              AppLogCategory.settings,
              'Developer mode unlock attempt failed (wrong password)',
            ),
            onCancel: () => Navigator.pop(context, false),
            cancelLabel: l10n.cancel,
          ),
        ),
      ),
    );
  }
}

/// v27.4: notification status card — DEVELOPER MODE ONLY. One glance
/// answers the whole v26–v27.4 saga: is the permission granted, can
/// exact alarms fire, is the app battery-exempt, does the active
/// reminders channel really carry high/max importance, and how many
/// notifications are actually scheduled right now. Every value is
/// read LIVE from the platform when the card builds and again when
/// the app resumes (returning from a system settings screen). A
/// problem row offers the same fix as the dedicated settings rows.
class _NotificationStatusCard extends ConsumerStatefulWidget {
  const _NotificationStatusCard();

  @override
  ConsumerState<_NotificationStatusCard> createState() =>
      _NotificationStatusCardState();
}

class _NotificationStatusCardState
    extends ConsumerState<_NotificationStatusCard> with WidgetsBindingObserver {
  bool _loaded = false;
  bool? _permOk;
  bool? _exactOk;
  bool? _batteryOk;
  Importance? _channelImportance;
  int? _pendingCount;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final svc = ref.read(notificationServiceProvider);
    final perm = await svc.notificationsPermissionGranted();
    final exact = await svc.canScheduleExactNotifications();
    final battery = await BatteryOptimization.isIgnoring();
    final importance = await svc.remindersChannelImportance();
    final pending = await svc.pendingNotificationCount();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _permOk = perm;
      _exactOk = exact;
      _batteryOk = battery;
      _channelImportance = importance;
      _pendingCount = pending;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final svc = ref.read(notificationServiceProvider);
    // OK only at high or max — anything lower lands in the shade's
    // silent section (the v27.3/v27.4 lesson). Unreadable = unknown.
    final bool? channelOk = !_loaded
        ? null
        : _channelImportance == null
            ? null
            : (_channelImportance == Importance.high ||
                _channelImportance == Importance.max);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.health_and_safety_rounded,
                  size: 20, color: LiquidPalette.primaryBlue),
              const SizedBox(width: 8),
              Text(l10n.notificationStatusTitle,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          _row(
            label: l10n.statusPermNotifications,
            ok: _loaded ? _permOk : null,
            onFix: _permOk == false
                ? () async {
                    await svc.requestPermission();
                    await _check();
                  }
                : null,
          ),
          _row(
            label: l10n.statusExactAlarm,
            ok: _loaded ? _exactOk : null,
            onFix: _exactOk == false
                ? () async {
                    await svc.requestExactAlarmPermission();
                    await _check();
                  }
                : null,
          ),
          _row(
            label: l10n.statusBattery,
            ok: _loaded ? _batteryOk : null,
            onFix: _batteryOk == false
                ? () async {
                    await BatteryOptimization.requestIgnore();
                    await _check();
                  }
                : null,
          ),
          _row(
            label: l10n.statusChannel,
            ok: channelOk,
          ),
          _row(
            label: l10n.statusPending,
            ok: null,
            valueOverride: _pendingCount == null ? null : '$_pendingCount',
          ),
        ],
      ),
    );
  }

  Widget _row({
    required String label,
    required bool? ok,
    String? valueOverride,
    VoidCallback? onFix,
  }) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final (icon, color, statusText) = switch ((ok, valueOverride)) {
      (_, String v) => (
          Icons.schedule_rounded,
          scheme.onSurface.withValues(alpha: 0.55),
          v
        ),
      (true, _) => (
          Icons.check_circle_rounded,
          LiquidPalette.success,
          l10n.statusOk
        ),
      (false, _) => (Icons.error_rounded, scheme.error, l10n.statusProblem),
      _ => (
          Icons.help_outline_rounded,
          scheme.onSurface.withValues(alpha: 0.45),
          l10n.statusUnknown
        ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Text(statusText,
              style: text.bodySmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w700)),
          if (onFix != null)
            TextButton(
              onPressed: onFix,
              child: Text(l10n.enableAction),
            ),
        ],
      ),
    );
  }
}
