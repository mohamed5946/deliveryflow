import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import 'invite_api.dart';
import 'invite_entry.dart';

/// First-launch registration gate: a BLOCKING invite-code screen shown
/// before anything else (home/shell) until a valid code is accepted.
/// No skip button; the Android back button is disabled here
/// (PopScope canPop: false). Existing installs see it exactly once
/// after updating, then `registered` persists and it never shows again.
///
/// Design C («جريء بالهوية») invite entry. Verification:
/// - Trial/staging builds that pass
///   `--dart-define=INVITE_API_BASE_URL=https://WORKER_HOST` redeem the
///   code against the Worker (`POST /v1/invite/redeem`).
/// - Builds without the define (including production) keep the
///   existing local gate check unchanged and make no network call.
class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({super.key, this.inviteConfig, this.inviteClient});

  /// Injectable for tests; defaults to the dart-define configuration.
  final InviteApiConfig? inviteConfig;
  final InviteApiClient? inviteClient;

  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
  /// Existing local registration code (unchanged). Exact match after
  /// trimming whitespace. Used only when no trial endpoint is set.
  static const _validCode = '510840';

  bool _saving = false;

  InviteApiConfig get _config =>
      widget.inviteConfig ?? InviteApiConfig.fromEnvironment;

  Future<InviteRedeemResult> _verify(String code) async {
    if (!_config.isConfigured) {
      // Safe unset behaviour: exactly the pre-existing local gate.
      return InviteRedeemResult(
        code.trim() == _validCode
            ? InviteRedeemStatus.success
            : InviteRedeemStatus.wrong,
      );
    }
    final client = widget.inviteClient ?? InviteApiClient(config: _config);
    return client.redeem(code: code, deviceId: await _deviceId());
  }

  /// Stable anonymous id for the Worker's per-device attempt limits.
  /// Random, carries no personal data, stored only on this device.
  Future<String?> _deviceId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString('invite_device_id');
      if (id == null || id.isEmpty) {
        final random = math.Random.secure();
        id = List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        await prefs.setString('invite_device_id', id);
      }
      return id;
    } catch (_) {
      return null; // deviceId is optional in the contract.
    }
  }

  Future<void> _onVerified() async {
    if (_saving) return;
    setState(() => _saving = true);
    await ref.read(settingsProvider.notifier).update((s) {
      s.registered = true;
      return s;
    });
    if (!mounted) return;
    context.go('/splash');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: InviteEntry(verify: _verify, onVerified: _onVerified),
      ),
    );
  }
}
