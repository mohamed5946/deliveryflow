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
import '../../core/update/updates_screen.dart';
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
import '../../theme/bin_eating_delete_button.dart';
import '../../theme/top_snack_bar.dart';
import '../../theme/pressable.dart';
import '../registration/elite_trial_invite_button.dart';
import '../registration/glass_otp.dart';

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
    final start = TimeOfDay(hour: p.startMinutes ~/ 60, minute: p.startMinutes % 60);
    final end = TimeOfDay(hour: p.endMinutes ~/ 60, minute: p.endMinutes % 60);
    final text = Theme.of(ctx).textTheme;
    final scheme = Theme.of(ctx).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Pressable(
            onTap: () => _editOrderPricePeriod(index),
            borderRadius: BorderRadius.circular(GlassTokens.radiusS),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  const Icon(Icons.schedule_rounded,
                      color: LiquidPalette.primaryBlue, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${start.format(ctx)} – ${end.format(ctx)} • '
                      '${formatMoney(p.priceEgp)} ${l10n.egpUnit}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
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
                  await ref.read(settingsProvider.notifier).update(
                      (s) => s..orderPricePeriods = next);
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
            title: Text(index == null
                ? l10n.addPricePeriod
                : l10n.editPricePeriod),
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
                    style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error),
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
                  final price =
                      double.tryParse(priceCtrl.text.trim());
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
    await ref.read(settingsProvider.notifier).update(
        (s) => s..orderPricePeriods = next);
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
          // v27.24: bin-eats-label animation; pops (true) only after it
          // completes, and the data is cleared only then.
          BinEatingDeleteButton(
            label: l10n.delete,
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

  Future<void> _showSheet(Widget body) {
    return showGlassBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SheetShell(child: body),
    );
  }

  void _showNotificationsSheet(UserSettings settings) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    final dailyTime = TimeOfDay(
        hour: settings.dailyReminderHour, minute: settings.dailyReminderMinute);
    _showSheet(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sheetTitle(l10n.notificationsSection),
          const SizedBox(height: 12),
          ..._notificationRows(
            l10n: l10n,
            settings: settings,
            notifier: notifier,
            dailyTime: dailyTime,
          ),
        ],
      ),
    );
  }

  void _showHelpSheet() {
    final l10n = AppLocalizations.of(context);
    _showSheet(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sheetTitle(l10n.helpSupport),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 12),
                GlassButton(
                  label: l10n.callUs,
                  icon: Icons.call_rounded,
                  onPressed: () => launchUrl(Uri.parse('tel:01557887719')),
                ),
                const SizedBox(height: 12),
                // v27.20: Mohamed's public portfolio website — opens
                // in the browser; falls back to copying the link
                // (never a dead button), like _openSupportEmail.
                GlassButton(
                  label: l10n.portfolioWebsite,
                  icon: Icons.language_rounded,
                  primary: false,
                  onPressed: _openPortfolioWebsite,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  // ── Build: profile hub (v27.26) ─────────────────────────────
  //
  // v27.26 restructure: the old build was one ~1000-line scroll with a
  // dozen titled boxes. The hub now keeps the identity card on top and
  // a menu of the section titles; tapping a title pushes a dedicated
  // detail page ([_ProfileDetailPage]) holding EXACTLY that section's
  // controls, moved not duplicated. Section list (11 rows — Mohamed
  // said "ten" approximately; these are the actual sections in code):
  // quick links, appearance (+ theme presets), automatic navigation,
  // notifications, language, time format, work preferences, salary,
  // data management, about, developer mode. Appearance merges the
  // theme rows and the presets grid (the "اختار الثيم" heading is kept
  // inside that screen); the about row uses the existing aboutApp
  // label so it does not duplicate the quick-links "التطبيق" title.

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    // v27.33: the Management hub card is visible ONLY to signed-in
    // managers; drivers never see it (and cannot open the route —
    // the Management screen itself denies them too).
    final cloudAccount = ref.watch(cloudAccountProvider).account;

    // Keep the header name field in sync with the stored name when it
    // changes elsewhere (e.g. the first-run setup card below).
    if (!_nameFocus.hasFocus && _nameCtrl.text != settings.displayName) {
      _nameCtrl.text = settings.displayName;
    }

    return GlassScaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + GlassTokens.navClearanceOf(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── أول مرة: إعداد الحساب ───────────────────────
              if (settings.displayName.isEmpty) ...[
                _setupCard(l10n, settings),
                const SizedBox(height: 12),
              ],
              // ── بطاقة الهوية ───────────────────────────────
              _identityCard(l10n, settings),
              const SizedBox(height: 12),
              // Elite-trial builds only (compile-time flag): preview
              // entry for the invite-code page. Renders nothing in
              // production.
              const EliteTrialInviteButton(),
              // ── قائمة الأقسام: بطاقة مستقلة لكل قسم ──
              // v27.31: separated cards (one card per section,
              // like the Weekly schedule day cards) + staggered
              // entrance with tab replay (TabReplayScope).
              TabReplayScope(
                tabIndex: 4,
                child: StaggeredScope(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StaggeredItem(
                        index: 0,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-quick'),
                            child: _hubRow(
                              icon: Icons.apps_rounded,
                              title: l10n.appSection,
                              sectionId: 'quick',
                              bodyBuilder: _quickLinksBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-appearance'),
                            child: _hubRow(
                              icon: Icons.palette_rounded,
                              title: l10n.appearanceSection,
                              sectionId: 'appearance',
                              bodyBuilder: _appearanceBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 2,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-autoNav'),
                            child: _hubRow(
                              icon: Icons.navigation_rounded,
                              title: l10n.autoNavSection,
                              sectionId: 'autoNav',
                              bodyBuilder: _autoNavBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 3,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-notifications'),
                            child: _hubRow(
                              icon: Icons.notifications_rounded,
                              title: l10n.notificationsSection,
                              sectionId: 'notifications',
                              bodyBuilder: _notificationsBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 4,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-language'),
                            child: _hubRow(
                              icon: Icons.language_rounded,
                              title: l10n.languageSection,
                              sectionId: 'language',
                              bodyBuilder: _languageBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 5,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-timeFormat'),
                            child: _hubRow(
                              icon: Icons.schedule_rounded,
                              title: l10n.timeFormatSection,
                              sectionId: 'timeFormat',
                              bodyBuilder: _timeFormatBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 6,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-workPrefs'),
                            child: _hubRow(
                              icon: Icons.work_outline_rounded,
                              title: l10n.workPrefsSection,
                              sectionId: 'workPrefs',
                              bodyBuilder: _workPrefsBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 7,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-salary'),
                            child: _hubRow(
                              icon: Icons.payments_rounded,
                              title: l10n.salarySection,
                              sectionId: 'salary',
                              bodyBuilder: _salaryBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 8,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-data'),
                            child: _hubRow(
                              icon: Icons.folder_copy_rounded,
                              title: l10n.dataSection,
                              sectionId: 'data',
                              bodyBuilder: _dataBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 9,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-about'),
                            child: _hubRow(
                              icon: Icons.info_rounded,
                              title: l10n.aboutApp,
                              sectionId: 'about',
                              bodyBuilder: _aboutBody,
                            ),
                          ),
                        ),
                      ),
                      StaggeredItem(
                        index: 10,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-developer'),
                            child: _hubRow(
                              icon: Icons.code_rounded,
                              title: l10n.developerMode,
                              sectionId: 'developer',
                              bodyBuilder: _developerBody,
                            ),
                          ),
                        ),
                      ),
                      // v27.33: cloud account (always visible) +
                      // Management (managers only, see above).
                      StaggeredItem(
                        index: 11,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassCard(
                            key: const ValueKey('hubCard-cloud'),
                            child: _menuRow(
                              icon: Icons.cloud_rounded,
                              label: 'Cloud account',
                              onTap: () => context.push('/cloud-account'),
                            ),
                          ),
                        ),
                      ),
                      // v27.33: Management hub card — managers only,
                      // and never while mustChangePassword is set
                      // (forced-change gate: no dashboard access
                      // until the password is changed).
                      if (cloudAccount != null &&
                          cloudAccount.isManager &&
                          !cloudAccount.mustChangePassword)
                        StaggeredItem(
                          index: 12,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GlassCard(
                              key: const ValueKey('hubCard-management'),
                              child: _menuRow(
                                icon: Icons.supervisor_account_rounded,
                                label: 'Management',
                                onTap: () => context.push('/management'),
                              ),
                            ),
                          ),
                        ),
                      // v27.38: "Updates" ROW like the sibling rows
                      // (icon + label + chevron) — replaces the
                      // v27.37 standalone bottom button, whose
                      // dialog-based check blanked the screen (see
                      // UpdatesScreen). Tapping opens the dedicated
                      // Updates screen, which owns the check button,
                      // the installed version, and the Automatic
                      // Updates toggle.
                      const StaggeredItem(
                        index: 13,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: UpdatesHubRow(
                              key: ValueKey('hubCard-updates')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// One hub menu row: icon + section title + chevron. Tapping pushes
  /// the section's detail page; back returns to this hub.
  Widget _hubRow({
    required IconData icon,
    required String title,
    required String sectionId,
    required _SectionBodyBuilder bodyBuilder,
  }) {
    return _menuRow(
      icon: icon,
      label: title,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _ProfileDetailPage(
            title: title,
            bodyBuilder: bodyBuilder,
          ),
        ),
      ),
    );
  }

  // ── Detail-screen bodies (moved, not rewritten) ───────────────
  //
  // Each body is built inside the detail page with live settings
  // (ref.watch), so toggles and values stay current after any change
  // — the hub only passes the builder, never a snapshot.

  Widget _quickLinksBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    return GlassCard(
      child: Column(
        children: [
          _menuRow(
            icon: Icons.bar_chart_rounded,
            label: l10n.reportsMenu,
            onTap: () => ctx.go('/reports'),
          ),
          const SizedBox(height: 4),
          _menuRow(
            icon: Icons.notifications_none_rounded,
            label: l10n.notificationsSection,
            onTap: () => _showNotificationsSheet(settings),
          ),
          const SizedBox(height: 4),
          _menuRow(
            icon: Icons.support_agent_rounded,
            label: l10n.helpSupport,
            onTap: _showHelpSheet,
          ),
        ],
      ),
    );
  }

  Widget _appearanceBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          child: Column(
            children: [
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
            ],
          ),
        ),
        const SizedBox(height: 12),
        _section(l10n.chooseTheme),
        _presetsGrid(settings, notifier),
      ],
    );
  }

  Widget _autoNavBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return GlassCard(
      child: Column(
        children: [
          _radioRow(
            icon: Icons.navigation_rounded,
            label: l10n.autoNavInApp,
            selected: settings.autoNavMode == 0,
            onTap: () => notifier.update((s) => s..autoNavMode = 0),
          ),
          const SizedBox(height: 4),
          _radioRow(
            icon: Icons.map_rounded,
            label: l10n.autoNavGoogleMaps,
            selected: settings.autoNavMode == 1,
            onTap: () => notifier.update((s) => s..autoNavMode = 1),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.autoNavGoogleMapsDesc,
            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.color
                      ?.withValues(alpha: 0.6),
                ),
          ),
        ],
      ),
    );
  }

  Widget _notificationsBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final dailyTime = TimeOfDay(
        hour: settings.dailyReminderHour, minute: settings.dailyReminderMinute);
    return GlassCard(
      child: Column(
        children: _notificationRows(
          l10n: l10n,
          settings: settings,
          notifier: notifier,
          dailyTime: dailyTime,
        ),
      ),
    );
  }

  Widget _languageBody(BuildContext ctx, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return GlassCard(
      child: Column(
        children: [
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
        ],
      ),
    );
  }

  Widget _timeFormatBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return GlassCard(
      child: Column(
        children: [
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
        ],
      ),
    );
  }

  Widget _workPrefsBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return GlassCard(
      child: Column(
        children: [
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
              onDone: (v) => notifier.update(
                  (s) => s..defaultBreakDurationMinutes = v?.toInt() ?? 30),
            ),
          ),
        ],
      ),
    );
  }

  Widget _salaryBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    // v27.40: per-order pricing — the order price comes from
    // time-of-day periods instead of the fixed order price, and
    // there is no daily fixed pay. Bonuses apply on top in both
    // modes, exactly as before.
    final perOrderPricing = settings.perOrderPricingEnabled;
    final periods = settings.orderPricePeriods;
    return GlassCard(
      child: Column(
        children: [
          _toggleRow(
            icon: Icons.schedule_rounded,
            label: l10n.perOrderPricing,
            value: perOrderPricing,
            onChanged: (v) async {
              await notifier
                  .update((s) => s..perOrderPricingEnabled = v);
              ref.read(appLogServiceProvider).info(
                    AppLogCategory.settings,
                    'Per-order pricing -> ${v ? 'ON' : 'OFF'} '
                    '(order price from time-of-day periods, '
                    'no daily fixed pay)',
                  );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 38, right: 4, bottom: 4),
            child: Text(
              l10n.perOrderPricingDesc,
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6)),
            ),
          ),
          const SizedBox(height: 4),
          // v27.40: returned/cancelled orders count toward pay like
          // normal orders — off by default. This MUST go through the
          // service (it re-balances every stored day total); a plain
          // settings write would leave the totals stale.
          _toggleRow(
            icon: Icons.undo_rounded,
            label: l10n.countReturnedAsNormal,
            value: settings.countReturnedAsNormal,
            onChanged: (v) async {
              await ref
                  .read(databaseServiceProvider)
                  .setCountReturnedAsNormal(v);
              ref.read(appLogServiceProvider).info(
                    AppLogCategory.settings,
                    'Count returned/cancelled as normal -> '
                    '${v ? 'ON' : 'OFF'} (day totals re-balanced)',
                  );
              bumpDataVersion(ref);
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 38, right: 4, bottom: 4),
            child: Text(
              l10n.countReturnedAsNormalDesc,
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6)),
            ),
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
                onDone: (v) =>
                    notifier.update((s) => s..dailyFixedPay = v),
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
          const SizedBox(height: 4),
          // v27.8: the learned mart location — the return
          // leg's arrival geofence target. Learned from trip
          // start points + confirmed return endpoints.
          // v27.9: tapping opens the map picker, where the
          // mart can also be pinned by hand (a manual pin
          // freezes learning) or cleared entirely.
          _valueRow(
            icon: Icons.store_rounded,
            label: l10n.martLocationLabel,
            value: settings.hasMart
                ? '${settings.martLat!.toStringAsFixed(5)}, '
                    '${settings.martLng!.toStringAsFixed(5)}'
                : l10n.martNotSaved,
            onTap: () => ctx.push('/mart-picker'),
          ),
        ],
      ),
    );
  }

  Widget _dataBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final db = ref.watch(databaseServiceProvider);
    final counts = db.recordCounts();
    return GlassCard(
      child: Column(
        children: [
          _actionRow(
            icon: Icons.download_rounded,
            label: l10n.exportRecordsCsv,
            onTap: _exportCsv,
          ),
          const SizedBox(height: 4),
          _actionRow(
            icon: Icons.backup_rounded,
            label: l10n.backupData,
            onTap: _backup,
          ),
          const SizedBox(height: 4),
          _actionRow(
            icon: Icons.restore_rounded,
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
            label: l10n.clearAllData,
            destructive: true,
            onTap: _clearAll,
          ),
        ],
      ),
    );
  }

  Widget _aboutBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    return GlassCard(
      child: Column(
        children: [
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
          const SizedBox(height: 4),
          // v27.20: portfolio website row (same destination
          // as the help sheet button).
          _valueRow(
            icon: Icons.language_rounded,
            label: l10n.portfolioWebsite,
            value: 'mohamed5946.github.io/portfolio',
            onTap: _openPortfolioWebsite,
          ),
          const SizedBox(height: 4),
          _aboutRow(l10n),
        ],
      ),
    );
  }

  Widget _developerBody(BuildContext ctx, WidgetRef ref) {
    final l10n = AppLocalizations.of(ctx);
    final settings = ref.watch(settingsProvider);
    return GlassCard(
      child: _valueRow(
        icon: Icons.code_rounded,
        label: l10n.developerMode,
        value: settings.developerModeUnlocked
            ? l10n.developerModeOn
            : l10n.developerModeOff,
        onTap: _onDeveloperModeTap,
      ),
    );
  }

  // ── بطاقة إعداد الحساب (أول مرة) ───────────────────────────

  Widget _setupCard(AppLocalizations l10n, UserSettings settings) {
    return GlassCard(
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
    return GlassCard(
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

  // ── صفوف الإشعارات (مشتركة بين القسم والـ sheet) ────────────

  List<Widget> _notificationRows({
    required AppLocalizations l10n,
    required UserSettings settings,
    required SettingsNotifier notifier,
    required TimeOfDay dailyTime,
  }) {
    return [
      _toggleRow(
        icon: Icons.notifications_none_rounded,
        label: l10n.endOfDayNotif,
        value: settings.dailyReminderEnabled,
        onChanged: (v) => _setReminder(v, daily: true),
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
        value: settings.shiftEndReminderEnabled,
        onChanged: _setShiftEndReminder,
      ),
      Padding(
        padding: const EdgeInsets.only(left: 38, right: 4, bottom: 4),
        child: Text(
          l10n.shiftEndReminderDesc,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6)),
        ),
      ),
      const SizedBox(height: 4),
      _timeRow2(
        label: l10n.notifTime,
        time: dailyTime,
        onTap: () => _pickTime(
          initial: dailyTime,
          onPick: (t) => notifier.update((s) => s
            ..dailyReminderHour = t.hour
            ..dailyReminderMinute = t.minute),
        ),
      ),
      const Divider(height: 20),
      _toggleRow(
        icon: Icons.notifications_rounded,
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
      // v27.24: fingerprint app lock (Instagram-style). Enabling proves
      // the OS prompt works first (probe auth) so the setting can never
      // be ON on a device that cannot actually unlock. When the device
      // reports no auth capability, the toggle is disabled with an
      // explanation instead of a fake ON state.
      // v27.26: the v27.24 handler swallowed the real OS error, so a
      // device where the prompt never appeared showed only the generic
      // toast. Now the enrolled-biometrics precheck AND the exact
      // failure (code + message, never biometric data) land in the
      // diagnostics log, and the toast names the specific failure.
      _toggleRow(
        icon: Icons.fingerprint_rounded,
        label: l10n.appLock,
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
      Padding(
        padding: const EdgeInsets.only(left: 38, right: 4, bottom: 4),
        child: Text(
          _appLockAvailable == false
              ? l10n.appLockUnavailable
              : l10n.appLockDesc,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6)),
        ),
      ),
      const SizedBox(height: 4),
      _timeRow2(
        label: l10n.dailyReminderTime,
        time: dailyTime,
        onTap: () => _pickTime(
          initial: dailyTime,
          onPick: (t) => notifier.update((s) => s
            ..dailyReminderHour = t.hour
            ..dailyReminderMinute = t.minute),
        ),
      ),
      // v27.4: the diagnostics tools (both notification tests, the
      // notification status card, the diagnostics log) are DEVELOPER
      // ONLY — hidden entirely until Developer Mode is unlocked with
      // the password (see the نسخة المطور entry at the end of this
      // screen). Mohamed's other users never see them.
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
      // v27: reminder-delivery health (exact alarm + battery exemption).
      // NOT developer-gated: these rows are user fixes, shown to
      // everyone only when action is needed.
      const _ReminderHealthRows(),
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
    return GlassCard(
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 5,
          mainAxisSpacing: 12,
          crossAxisSpacing: 8,
          childAspectRatio: 0.78,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

  Widget _sheetTitle(String title) {
    final text = Theme.of(context).textTheme;
    return Text(
      title,
      style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      textAlign: TextAlign.center,
    );
  }

  /// Mockup radio row: icon + label on the right, radio dot on the left.
  Widget _radioRow({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final text = Theme.of(context).textTheme;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassTokens.radiusS),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: LiquidPalette.primaryBlue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
            _radioDot(selected),
          ],
        ),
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

  /// Mockup toggle row: icon + label on the right, switch on the left.
  Widget _toggleRow({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool enabled = true,
  }) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Row(
        children: [
          Icon(icon, color: LiquidPalette.primaryBlue, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? () => onChanged(!value) : null,
              child: Text(label,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ),
          Switch(value: value, onChanged: enabled ? onChanged : null),
        ],
      ),
    );
  }

  /// Mockup time row: label on the right, time + chevron on the left.
  Widget _timeRow2({
    required String label,
    required TimeOfDay time,
    required VoidCallback onTap,
  }) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassTokens.radiusS),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: scheme.onSurface.withValues(alpha: 0.35),
                ),
                const SizedBox(width: 4),
                Text(
                  time.format(context),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Menu row: icon + label on the right, chevron on the left.
  Widget _menuRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassTokens.radiusS),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: LiquidPalette.primaryBlue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style:
                      text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: scheme.onSurface.withValues(alpha: 0.35),
            ),
          ],
        ),
      ),
    );
  }

  /// Menu row: icon + label on the right, value + chevron on the left.
  ///
  /// v27.26 text-layout fix: the old version gave the label an
  /// [Expanded] and the value an UNBOUNDED width. A long Latin value
  /// (portfolio URL, email) then measured at its full intrinsic width,
  /// squeezed the label's [Expanded] to ~0px, and the Arabic label
  /// stacked letter-by-letter vertically (reproduced in a widget test:
  /// label height 320px for a short label). Now both sides are bounded
  /// flex children and single-line with ellipsis: the label can never
  /// collapse, the value truncates instead of overflowing, and no text
  /// ever stacks or overlaps.
  ///
  /// v27.30 split-half fix: the v27.26 flex children were both loose,
  /// so a SHORT value sat right next to the label in the middle of
  /// the row instead of at the far edge. Now the label/value pair
  /// lives in a full-width inner Row with spaceBetween: the label is
  /// pinned to the start edge and the value to the end edge (mirrored
  /// automatically in RTL), with clear separation between them.
  Widget _valueRow({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassTokens.radiusS),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: LiquidPalette.primaryBlue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    flex: 1,
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: scheme.onSurface.withValues(alpha: 0.35),
            ),
          ],
        ),
      ),
    );
  }

  /// Menu action row: icon + label on the right, chevron on the left.
  Widget _actionRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final color = destructive ? scheme.error : LiquidPalette.primaryBlue;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassTokens.radiusS),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: destructive ? scheme.error : null)),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: destructive
                  ? scheme.error.withValues(alpha: 0.7)
                  : scheme.onSurface.withValues(alpha: 0.35),
            ),
          ],
        ),
      ),
    );
  }

  /// Menu info row: icon + label on the right, static value on the left.
  /// [wrapValue] (v27.4) lets the value wrap onto multiple lines in
  /// full — used by the designer credit, which used to truncate with
  /// an ellipsis on narrow phones.
  ///
  /// v27.30 split-half fix: the old layout gave the label a tight
  /// [Expanded] and the value a loose [Flexible], so a SHORT value's
  /// box sat right after the label's half-width box — i.e. in the
  /// middle of the row — instead of at the far edge. Now the pair
  /// lives in a full-width inner Row with spaceBetween, exactly like
  /// [_valueRow]: label pinned to the start edge, value pinned to the
  /// end edge (mirrored automatically in RTL).
  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    bool wrapValue = false,
  }) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment:
            wrapValue ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Icon(icon, color: LiquidPalette.primaryBlue, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: wrapValue
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Flexible(
                  flex: 1,
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Text(value,
                      maxLines: wrapValue ? null : 1,
                      overflow: wrapValue
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aboutRow(AppLocalizations l10n) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.privacy_tip_rounded,
              color: LiquidPalette.primaryBlue, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.privacyInfo,
                    style:
                        text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(l10n.privacyBody,
                    style: text.bodySmall,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom-sheet shell: dark surface is near-black #1C1C1E-based (never
/// navy), light surface is white glass — matching the mockup identity.
class _SheetShell extends StatelessWidget {
  final Widget child;

  const _SheetShell({required this.child});

  @override
  Widget build(BuildContext context) {
    // v27.41: glass sheet body (was opaque darkSurface / white .92).
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Glass(
        blur: true,
        borderRadius: const BorderRadius.vertical(
            top: Radius.circular(GlassTokens.radiusL)),
        child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: SingleChildScrollView(child: child),
        ),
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
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: warn.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(GlassTokens.radiusS),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(GlassTokens.radiusS),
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

/// v27.26: one profile detail screen. The hub passes only a title and
/// a body builder; the builder runs inside this page with live settings,
/// so every control behaves exactly as it did in the old long scroll.
/// Back (AppBar) pops to the hub.
typedef _SectionBodyBuilder = Widget Function(
    BuildContext context, WidgetRef ref);

class _ProfileDetailPage extends ConsumerWidget {
  const _ProfileDetailPage({required this.title, required this.bodyBuilder});

  final String title;
  final _SectionBodyBuilder bodyBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassScaffold(
      appBar: AppBar(title: Text(title)),
      body: SingleChildScrollView(
        // v27.42: pushed over the shell — clear the nav pill.
        padding: EdgeInsets.fromLTRB(16, 16, 16,
            16 + GlassTokens.navClearanceOf(context)),
        child: bodyBuilder(context, ref),
      ),
    );
  }
}
