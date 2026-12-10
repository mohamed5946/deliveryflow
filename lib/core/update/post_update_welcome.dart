import 'package:deliveryflow/l10n/gen/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/design_system.dart';
import '../logging/app_log_service.dart';

/// v27.41 (item 9): one-time post-update welcome dialog —
/// «أي خدمة يا اخواتي مغربي وأبانوب» with a single «خلصانة» button.
///
/// SEMANTICS (Mohamed's clarification, overriding the plan's
/// full-screen idea):
/// - A glass dialog (stage-4 two-layer [GlassAlertDialog]), shown
///   ONCE, on the first launch of this update, as a welcome.
/// - EXISTING users only, never fresh installs. "Existing" is the
///   snapshot taken in main() right after the database opens —
///   registered && onboardingDone BEFORE this session could change
///   either flag. Reading the live settings at shell time would be
///   wrong: a fresh install reaches the shell only after finishing
///   registration + onboarding, so by then it looks identical to an
///   upgrader. The snapshot is injected through
///   [postUpdateExistingUserProvider]; its default is null
///   (unknown — tests/previews), which means "do nothing at all",
///   not even the silent store.
/// - Fresh install: never shown; the current versionCode is stored
///   silently so it can never appear on a later launch either.
/// - Skip-version: a user who jumps straight past 74 (e.g. 73 → 75)
///   still sees it once on that first launch >= 74 — "once with
///   this update", read friendly. Dismissing stores the CURRENT
///   code (>= 74), so it never shows again on any later version.
/// - Dismissal: barrierDismissible is false (one-tap welcome; the
///   button is the way out). Android Back is intercepted by
///   PopScope and treated exactly like the button — marks seen,
///   same exit animation — so there is no trap and no path that
///   leaves it to reappear. Seen is persisted BEFORE the pop; if
///   the prefs write itself fails, the failure is logged and the
///   dialog still closes (it may then reappear next launch, which
///   beats trapping the user).
/// - Sequencing: the router runs this BEFORE the automatic update
///   check (AppUpdateLaunchCheck.beforeCheck) and awaits it, so
///   the welcome and a possible Software Update screen never stack.

/// The versionCode this welcome belongs to (v27.41.0+74).
const int postUpdateWelcomeVersionCode = 75;

/// SharedPreferences key holding the versionCode at which the
/// welcome was seen (or silently suppressed on a fresh install).
/// Same `df_` convention as the rest of the update module.
const String postUpdateSeenCodeKey = 'df_post_update_seen_code';

/// Existing-user snapshot captured in main() at process start:
/// true = registered && onboardingDone before this session ran,
/// false = fresh / unfinished first run, null = unknown (default;
/// the welcome then does nothing).
final postUpdateExistingUserProvider = Provider<bool?>((ref) => null);

enum PostUpdateWelcomeDecision {
  /// Show the dialog now; mark seen on dismissal.
  show,

  /// Fresh install: store the current code without showing.
  storeSilently,

  /// Already seen, or this build predates the welcome: do nothing
  /// (and store nothing, so the welcome still fires when the user
  /// actually reaches versionCode 74).
  nothing,
}

/// Pure decision, unit-tested in v27_41_post_update_test.dart.
PostUpdateWelcomeDecision decidePostUpdateWelcome({
  required int? storedCode,
  required int currentCode,
  required bool existingUser,
}) {
  if (currentCode < postUpdateWelcomeVersionCode) {
    return PostUpdateWelcomeDecision.nothing;
  }
  if (storedCode != null && storedCode >= postUpdateWelcomeVersionCode) {
    return PostUpdateWelcomeDecision.nothing;
  }
  return existingUser
      ? PostUpdateWelcomeDecision.show
      : PostUpdateWelcomeDecision.storeSilently;
}

/// Runs the welcome gate once. Never throws: any failure is logged
/// and leaves the stored code untouched, so the next launch simply
/// retries the decision.
Future<void> maybeShowPostUpdateWelcome(
  BuildContext context, {
  required bool? existingUserAtLaunch,
  AppLogService? log,
  SharedPreferences? prefs,
  int? currentCodeOverride,
}) async {
  if (existingUserAtLaunch == null) return;
  try {
    final store = prefs ?? await SharedPreferences.getInstance();
    final current = currentCodeOverride ?? await _currentVersionCode();
    if (current == null) {
      log?.warn(AppLogCategory.system,
          'Post-update welcome skipped: installed build number unreadable');
      return;
    }
    final decision = decidePostUpdateWelcome(
      storedCode: store.getInt(postUpdateSeenCodeKey),
      currentCode: current,
      existingUser: existingUserAtLaunch,
    );
    switch (decision) {
      case PostUpdateWelcomeDecision.nothing:
        return;
      case PostUpdateWelcomeDecision.storeSilently:
        await store.setInt(postUpdateSeenCodeKey, current);
        log?.info(AppLogCategory.system,
            'Post-update welcome suppressed (fresh install), '
            'stored code $current');
        return;
      case PostUpdateWelcomeDecision.show:
        if (!context.mounted) return;
        log?.info(AppLogCategory.system,
            'Post-update welcome shown (build $current)');
        await _showWelcomeDialog(
          context,
          onDismissed: () async {
            // Persist seen BEFORE the exit animation/pop.
            try {
              await store.setInt(postUpdateSeenCodeKey, current);
            } catch (e) {
              log?.warn(AppLogCategory.system,
                  'Post-update welcome: storing seen code failed',
                  error: e);
            }
            log?.info(AppLogCategory.system,
                'Post-update welcome dismissed, stored code $current');
          },
        );
        return;
    }
  } catch (e) {
    log?.warn(AppLogCategory.system, 'Post-update welcome failed',
        error: e);
  }
}

Future<int?> _currentVersionCode() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber);
  } catch (_) {
    return null;
  }
}

/// The dialog itself: stage-4 two-layer glass, PlayHub barrier,
/// fade + slight scale/slide in and out (300ms, easeOutCubic —
/// the SmoothPageRoute motion). showGeneralDialog
/// instead of showGlassDialog because the latter has no custom
/// transition; the surface is the same [GlassAlertDialog].
Future<void> _showWelcomeDialog(
  BuildContext context, {
  required Future<void> Function() onDismissed,
}) {
  final l10n = AppLocalizations.of(context);
  var dismissing = false;
  Future<void> dismiss(BuildContext dialogContext) async {
    if (dismissing) return;
    dismissing = true;
    await onDismissed();
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
  }

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: GlassTokens.dialogBarrier,
    useRootNavigator: false,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (dialogContext, _, __) => PopScope(
      // Back = same as the button: mark seen, animated exit.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) dismiss(dialogContext);
      },
      child: GlassAlertDialog(
        title: Text(
          l10n.postUpdateWelcomeTitle,
          textAlign: TextAlign.center,
        ),
        content: const SizedBox.shrink(),
        actions: [
          GlassButton(
            key: const ValueKey('post-update-welcome-done'),
            label: l10n.postUpdateWelcomeDone,
            onPressed: () => dismiss(dialogContext),
          ),
        ],
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}
