import 'package:flutter/material.dart';

import '../../core/elite_trial.dart';
import 'invite_api.dart';
import 'invite_entry.dart';

/// Trial-only entry point to preview the invite-code page
/// (Design C, [InviteEntry]) without touching registration state.
///
/// Visible ONLY in elite-trial builds
/// (`--dart-define=ELITE_TRIAL=true`); in production [kEliteTrial]
/// is a compile-time false, so this renders nothing and the trial
/// page is tree-shaken out. [enabled] is injectable for tests.
class EliteTrialInviteButton extends StatelessWidget {
  const EliteTrialInviteButton({super.key, this.enabled = kEliteTrial});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        key: const ValueKey('eliteTrialInviteButton'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const EliteTrialInvitePage(),
          ),
        ),
        icon: const Icon(Icons.vpn_key_rounded),
        label: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text('تجربة: صفحة كود الدعوة', softWrap: true)),
            SizedBox(width: 8),
            _TrialBadge(),
          ],
        ),
      ),
    );
  }
}

class _TrialBadge extends StatelessWidget {
  const _TrialBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFD4A017),
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Text(
        'TRIAL',
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// Preview page for [InviteEntry]. Verification is simulated
/// locally: any complete 6-digit code succeeds after a short
/// delay, nothing is redeemed, no account/registration state is
/// changed, and no network call is made.
class EliteTrialInvitePage extends StatelessWidget {
  const EliteTrialInvitePage({super.key});

  Future<InviteRedeemResult> _demoVerify(String code) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return const InviteRedeemResult(InviteRedeemStatus.success);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Container(
              width: double.infinity,
              color: const Color(0xFFFFF6DE),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.science_rounded,
                    color: Color(0xFF8A6400),
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'وضع تجربة — أي كود من 6 أرقام هيعدّي، ومفيش '
                      'حساب هيتفعّل',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF8A6400),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: InviteEntry(
              verify: _demoVerify,
              onVerified: () => Navigator.of(context).maybePop(),
            ),
          ),
        ],
      ),
    );
  }
}
